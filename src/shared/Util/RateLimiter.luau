--!strict
-- Token-bucket rate limiter, one bucket per player.
-- Each player gets `burst` tokens; one call spends one; tokens refill at
-- `rate` per second. A call with no token left is refused.

export type RateLimiter = {
	allow: (self: RateLimiter, player: Player) -> boolean,
	forget: (self: RateLimiter, player: Player) -> (),
}

type Bucket = { tokens: number, last: number }

type Impl = RateLimiter & {
	rate: number,
	burst: number,
	buckets: { [Player]: Bucket },
}

local RateLimiter = {}

local function allow(self: Impl, player: Player): boolean
	local now = os.clock()
	local bucket = self.buckets[player]
	if not bucket then
		bucket = { tokens = self.burst, last = now }
		self.buckets[player] = bucket
	end
	bucket.tokens = math.min(self.burst, bucket.tokens + (now - bucket.last) * self.rate)
	bucket.last = now
	if bucket.tokens >= 1 then
		bucket.tokens -= 1
		return true
	end
	return false
end

local function forget(self: Impl, player: Player)
	self.buckets[player] = nil
end

function RateLimiter.new(rate: number, burst: number): RateLimiter
	local impl = {
		rate = rate,
		burst = burst,
		buckets = {},
		allow = allow,
		forget = forget,
	}
	return (impl :: any) :: RateLimiter
end

return RateLimiter
