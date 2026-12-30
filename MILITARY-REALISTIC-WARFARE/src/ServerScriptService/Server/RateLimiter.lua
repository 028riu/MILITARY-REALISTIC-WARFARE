--!nonstrict
-- ============================================================================
--  RATE LIMITER — token bucket per player per action bucket.
--  Clients that keep exceeding limits are kicked after enough strikes.
-- ============================================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local RateLimiter = {}
RateLimiter.__index = RateLimiter

local STRIKE_WINDOW = 30
local MAX_STRIKES = 30

function RateLimiter.new()
	return setmetatable({
		buckets = {}, -- [player][bucket] = { tokens, last, }
		strikes = {}, -- [player] = { times }
	}, RateLimiter)
end

function RateLimiter:Check(player, bucketName)
	local limits = Config.RateLimits[bucketName] or Config.RateLimits.default
	local burst, rate = limits[1], limits[2]
	local now = os.clock()
	local perPlayer = self.buckets[player]
	if not perPlayer then
		perPlayer = {}
		self.buckets[player] = perPlayer
	end
	local bucket = perPlayer[bucketName]
	if not bucket then
		bucket = { tokens = burst, last = now }
		perPlayer[bucketName] = bucket
	end
	bucket.tokens = math.min(burst, bucket.tokens + (now - bucket.last) * rate)
	bucket.last = now
	if bucket.tokens >= 1 then
		bucket.tokens -= 1
		return true
	end
	self:AddStrike(player)
	return false
end

function RateLimiter:AddStrike(player)
	local now = os.clock()
	local times = self.strikes[player]
	if not times then
		times = {}
		self.strikes[player] = times
	end
	table.insert(times, now)
	while #times > 0 and now - times[1] > STRIKE_WINDOW do
		table.remove(times, 1)
	end
	if #times >= MAX_STRIKES then
		self.strikes[player] = nil
		self.buckets[player] = nil
		player:Kick("Rate limit exceeded. Please rejoin.")
	end
end

function RateLimiter:Remove(player)
	self.buckets[player] = nil
	self.strikes[player] = nil
end

return RateLimiter
