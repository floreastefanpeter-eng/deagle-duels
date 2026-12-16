--!strict
-- The shape of a player's saved data, its version, and how to upgrade old
-- saves.
--
-- Changing the data later:
--   1. add the new field to Template (ProfileStore fills it in for old
--      saves by itself, with the template value),
--   2. if an old value must be converted, bump VERSION and add a step to
--      MIGRATIONS that turns version N-1 data into version N.
-- Never rename or delete a field without a migration step.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Schema = {}

Schema.STORE_NAME = "PlayerData"
Schema.VERSION = 1

export type PlayerData = {
	schemaVersion: number,
	wins: number,
	losses: number,
	kills: number,
	deaths: number,
	headshots: number,
	matches: number,
	coins: number,
	mmr: number,
	ownedSkins: { string },
	equippedSkin: string,
	-- Ranked: the season these numbers are for (a new season resets them,
	-- see SeasonService), and the past seasons' results.
	season: number,
	rankedWins: number,
	rankedLosses: number,
	rankedMatches: number,
	peakMmr: number,
	seasonHistory: { { season: number, mmr: number, tier: string } },
	-- Daily missions for the day `dailyDay` (days since 1970, UTC), the
	-- login streak, and promo codes already used.
	dailyDay: number,
	daily: { { id: string, progress: number, done: boolean } },
	lastLoginDay: number,
	streak: number,
	redeemedCodes: { string },
	settings: { sensitivity: number, fov: number, volume: number },
	-- Robux receipts already granted (so a retried receipt never pays twice).
	purchaseIds: { string },
	-- Account level: total XP, the highest level whose road reward was
	-- given, and the title shown above the head (Shared/Levels).
	xp: number,
	rewardedLevel: number,
	title: string,
	-- Best aim range score, and whether the first-time tutorial is done.
	rangeBest: number,
	tutorialDone: boolean,
	-- Achievements unlocked (Shared/Achievements ids), and matches won
	-- without losing a round (for "Flawless").
	achievements: { string },
	flawlessWins: number,
}

Schema.Template = {
	schemaVersion = Schema.VERSION,
	wins = 0,
	losses = 0,
	kills = 0,
	deaths = 0,
	headshots = 0,
	matches = 0,
	coins = 0,
	mmr = Config.Economy.START_MMR,
	ownedSkins = { "Default" },
	equippedSkin = "Default",
	season = 0,
	rankedWins = 0,
	rankedLosses = 0,
	rankedMatches = 0,
	peakMmr = Config.Economy.START_MMR,
	seasonHistory = {},
	dailyDay = 0,
	daily = {},
	lastLoginDay = 0,
	streak = 0,
	redeemedCodes = {},
	settings = {
		sensitivity = Config.Settings.SENSITIVITY.default,
		fov = Config.Settings.FOV.default,
		volume = Config.Settings.VOLUME.default,
	},
	purchaseIds = {},
	xp = 0,
	rewardedLevel = 1,
	title = "Rookie",
	rangeBest = 0,
	tutorialDone = false,
	achievements = {},
	flawlessWins = 0,
} :: PlayerData

-- MIGRATIONS[n] upgrades data from version n - 1 to version n.
local MIGRATIONS: { [number]: (data: { [string]: any }) -> () } = {}

local COUNTERS = {
	"wins",
	"losses",
	"kills",
	"deaths",
	"headshots",
	"matches",
	"coins",
	"mmr",
	"season",
	"rankedWins",
	"rankedLosses",
	"rankedMatches",
	"peakMmr",
	"dailyDay",
	"lastLoginDay",
	"streak",
	"xp",
	"rewardedLevel",
	"rangeBest",
	"flawlessWins",
}

local function cleanNumber(value: unknown, default: number): number
	if typeof(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return default
	end
	return math.max(0, math.floor(value))
end

-- A setting value inside its range and on its step (default if broken).
function Schema.clampSetting(
	value: unknown,
	range: {
		read min: number,
		read max: number,
		read step: number,
		read default: number,
	}
): number
	if typeof(value) ~= "number" or value ~= value then
		return range.default
	end
	local stepped = math.floor((value - range.min) / range.step + 0.5) * range.step + range.min
	return math.clamp(math.floor(stepped * 100 + 0.5) / 100, range.min, range.max)
end

-- Brings loaded data up to the current version and repairs anything that
-- is not the right type (so a broken save never breaks the game).
function Schema.upgrade(raw: { [string]: any }): PlayerData
	local version = cleanNumber(raw.schemaVersion, 1)
	while version < Schema.VERSION do
		version += 1
		local step = MIGRATIONS[version]
		if step then
			step(raw)
		end
	end
	raw.schemaVersion = Schema.VERSION

	local template = Schema.Template :: any
	for _, key in COUNTERS do
		raw[key] = cleanNumber(raw[key], template[key])
	end
	if typeof(raw.ownedSkins) ~= "table" then
		raw.ownedSkins = { "Default" }
	end
	local skins: { string } = {}
	for _, skin in raw.ownedSkins do
		if typeof(skin) == "string" and not table.find(skins, skin) then
			table.insert(skins, skin)
		end
	end
	if not table.find(skins, "Default") then
		table.insert(skins, 1, "Default")
	end
	raw.ownedSkins = skins
	if typeof(raw.equippedSkin) ~= "string" or not table.find(skins, raw.equippedSkin) then
		raw.equippedSkin = "Default"
	end
	local receipts: { string } = {}
	if typeof(raw.purchaseIds) == "table" then
		for _, id in raw.purchaseIds do
			if typeof(id) == "string" then
				table.insert(receipts, id)
			end
		end
	end
	raw.purchaseIds = receipts
	raw.tutorialDone = raw.tutorialDone == true
	local unlocked: { string } = {}
	if typeof(raw.achievements) == "table" then
		for _, id in raw.achievements do
			if typeof(id) == "string" and not table.find(unlocked, id) then
				table.insert(unlocked, id)
			end
		end
	end
	raw.achievements = unlocked
	if typeof(raw.title) ~= "string" or #raw.title > 24 then
		raw.title = "Rookie"
	end
	local history = {}
	if typeof(raw.seasonHistory) == "table" then
		for _, entry in raw.seasonHistory do
			if
				typeof(entry) == "table"
				and typeof(entry.season) == "number"
				and typeof(entry.mmr) == "number"
				and typeof(entry.tier) == "string"
			then
				table.insert(history, { season = entry.season, mmr = entry.mmr, tier = entry.tier })
			end
		end
	end
	raw.seasonHistory = history
	local daily = {}
	if typeof(raw.daily) == "table" then
		for _, entry in raw.daily do
			if
				typeof(entry) == "table"
				and typeof(entry.id) == "string"
				and typeof(entry.progress) == "number"
			then
				table.insert(daily, {
					id = entry.id,
					progress = cleanNumber(entry.progress, 0),
					done = entry.done == true,
				})
			end
		end
	end
	raw.daily = daily
	local codes: { string } = {}
	if typeof(raw.redeemedCodes) == "table" then
		for _, code in raw.redeemedCodes do
			if typeof(code) == "string" then
				table.insert(codes, code)
			end
		end
	end
	raw.redeemedCodes = codes
	local settings: { [string]: unknown } = if typeof(raw.settings) == "table"
		then raw.settings :: any
		else {}
	raw.settings = {
		sensitivity = Schema.clampSetting(settings.sensitivity, Config.Settings.SENSITIVITY),
		fov = Schema.clampSetting(settings.fov, Config.Settings.FOV),
		volume = Schema.clampSetting(settings.volume, Config.Settings.VOLUME),
	}
	return raw :: any
end

return Schema
