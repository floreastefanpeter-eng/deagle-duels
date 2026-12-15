--!strict
-- Daily missions, the login streak and promo codes.
--
-- Missions: every day (00:00 UTC) each player gets Config.Daily.COUNT
-- missions from Config.Daily.MISSIONS, picked with a seed made of the day
-- and their UserId (so rejoining the same day gives the same ones).
-- MatchService reports what happened (record: "Kill" x3, "Win"...); a
-- mission that reaches its goal pays its coins right away, once.
--
-- Streak: the first join of a day continues the streak if they also joined
-- yesterday, otherwise it starts again at 1. Each streak day pays
-- STREAK_REWARDS[day] (the last value from day 7 on).
--
-- Promo codes: RedeemCode remote (rate limited) with the typed text. The
-- code must be in Config.PromoCodes, not expired, and not used by this
-- player before. After PROMO_MAX_FAILS wrong codes a player waits
-- PROMO_LOCK_TIME seconds, so codes cannot be guessed by trying many.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Schema = require(script.Parent.Parent.Data.Schema)
local DataService = require(script.Parent.DataService)

local DailyService = {}

export type Event = "Match" | "Win" | "Kill" | "Headshot" | "RoundWin" | "RankedWin"

local CHECK_EVERY = 30

local fails: { [Player]: { count: number, lockedUntil: number } } = {}

local function today(): number
	return math.floor(os.time() / 86400)
end

local function missionById(id: string): any
	for _, mission in Config.Daily.MISSIONS do
		if mission.id == id then
			return mission
		end
	end
	return nil
end

-- The day's missions for this player (same day + player = same picks).
local function pick(
	day: number,
	userId: number
): { { id: string, progress: number, done: boolean } }
	local random = Random.new(day * 100003 + userId % 100003)
	local ids = {}
	for _, mission in Config.Daily.MISSIONS do
		table.insert(ids, mission.id)
	end
	for i = #ids, 2, -1 do
		local j = random:NextInteger(1, i)
		ids[i], ids[j] = ids[j], ids[i]
	end
	local list = {}
	for i = 1, math.min(Config.Daily.COUNT, #ids) do
		table.insert(list, { id = ids[i], progress = 0, done = false })
	end
	return list
end

-- New day for this player: fresh missions and the streak step. Runs inside
-- a DataService.update. Returns the streak coins paid (0 if none).
local function rollDay(player: Player, data: Schema.PlayerData, day: number): number
	if data.dailyDay ~= day then
		data.dailyDay = day
		data.daily = pick(day, player.UserId)
	end
	if data.lastLoginDay == day then
		return 0
	end
	data.streak = if data.lastLoginDay == day - 1 then data.streak + 1 else 1
	data.lastLoginDay = day
	local rewards = Config.Daily.STREAK_REWARDS
	local coins = rewards[math.min(data.streak, #rewards)]
	data.coins += coins
	return coins
end

-- Makes sure the player's day is today (missions + streak).
function DailyService.check(player: Player)
	local data = DataService.get(player)
	local day = today()
	if not data or (data.dailyDay == day and data.lastLoginDay == day) then
		return
	end
	local streakCoins = 0
	local streak = 0
	DataService.update(player, function(live)
		streakCoins = rollDay(player, live, day)
		streak = live.streak
	end)
	if streakCoins > 0 then
		Remotes.DuelNotice.fire(player, `DAY {streak} LOGIN STREAK · +{streakCoins} COINS`)
	end
	DataService.saveSoon(player)
end

-- MatchService reports progress (never for bot matches).
function DailyService.record(player: Player, event: Event, amount: number)
	if amount <= 0 or not DataService.isLoaded(player) then
		return
	end
	DailyService.check(player)
	local finished: { any } = {}
	DataService.update(player, function(data)
		for _, entry in data.daily do
			local mission = missionById(entry.id)
			if not mission or entry.done or mission.event ~= event then
				continue
			end
			entry.progress = math.min(entry.progress + amount, mission.goal)
			if entry.progress >= mission.goal then
				entry.done = true
				data.coins += mission.reward
				table.insert(finished, mission)
			end
		end
	end)
	for _, mission in finished do
		Remotes.DuelNotice.fire(
			player,
			`MISSION DONE · {string.upper(mission.text)} · +{mission.reward} COINS`
		)
	end
end

local function redeem(player: Player, typed: string)
	local function answer(ok: boolean, message: string)
		Remotes.CodeResult.fire(player, { ok = ok, message = message })
	end
	if not DataService.isLoaded(player) then
		answer(false, "Your data is still loading.")
		return
	end
	local state = fails[player]
	if state and os.clock() < state.lockedUntil then
		answer(false, "Too many wrong codes. Try again in a few minutes.")
		return
	end
	local code = string.upper((string.gsub(typed, "%s", "")))
	local promo = Config.PromoCodes[code]
	if not promo or (promo.expiresAt and os.time() > promo.expiresAt) then
		local entry = state or { count = 0, lockedUntil = 0 }
		entry.count += 1
		if entry.count >= Config.PROMO_MAX_FAILS then
			entry.count = 0
			entry.lockedUntil = os.clock() + Config.PROMO_LOCK_TIME
		end
		fails[player] = entry
		answer(false, if promo then "This code has expired." else "Unknown code.")
		return
	end
	local result = "You already used this code."
	local ok = false
	DataService.update(player, function(data)
		if table.find(data.redeemedCodes, code) then
			return
		end
		table.insert(data.redeemedCodes, code)
		local gifts = {}
		local coins = promo.coins
		if coins and coins > 0 then
			data.coins += coins
			table.insert(gifts, `{coins} coins`)
		end
		local skinId = promo.skin
		local skin = if skinId then Skins.get(skinId) else nil
		if skin then
			if table.find(data.ownedSkins, skin.id) then
				local refund = Skins.DUPLICATE_REFUND[skin.rarity]
				data.coins += refund
				table.insert(gifts, `{refund} coins (you had {skin.name})`)
			else
				table.insert(data.ownedSkins, skin.id)
				table.insert(gifts, `the {skin.name} skin`)
			end
		end
		ok = true
		result = `Code redeemed: {table.concat(gifts, " + ")}!`
	end)
	if ok then
		fails[player] = nil
		DataService.saveSoon(player)
		Log.info("DailyService", `{player.Name} redeemed {code}`)
	end
	answer(ok, result)
end

function DailyService.start()
	DataService.onLoaded(DailyService.check)
	Remotes.RedeemCode.connect(redeem)
	Players.PlayerRemoving:Connect(function(player)
		fails[player] = nil
	end)
	-- Midnight while playing: new missions and the next streak day.
	task.spawn(function()
		while true do
			task.wait(CHECK_EVERY)
			for _, player in Players:GetPlayers() do
				DailyService.check(player)
			end
		end
	end)
end

return DailyService
