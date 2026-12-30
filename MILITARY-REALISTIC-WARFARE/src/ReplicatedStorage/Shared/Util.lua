--!nonstrict
-- ============================================================================
--  UTIL — small helpers shared by every system.
-- ============================================================================

local Util = {}

function Util.Copy(value)
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in pairs(value) do
		out[k] = Util.Copy(v)
	end
	return out
end

function Util.ShallowCopy(t)
	local out = {}
	for k, v in pairs(t) do
		out[k] = v
	end
	return out
end

-- Deep-merge `overrides` into `base` without mutating `base`.
function Util.Merge(base, overrides)
	local out = Util.Copy(base)
	if type(overrides) ~= "table" then
		return out
	end
	for k, v in pairs(overrides) do
		if type(v) == "table" and type(out[k]) == "table" then
			out[k] = Util.Merge(out[k], v)
		else
			out[k] = Util.Copy(v)
		end
	end
	return out
end

-- Keeps only keys present in `schema`, and only when the value has the same
-- basic type as the schema default. Array tables are copied element-wise.
function Util.Sanitize(schema, input)
	local out = Util.Copy(schema)
	if type(input) ~= "table" then
		return out
	end
	local isArray = #schema > 0
	if isArray then
		local list = {}
		local proto = schema[1]
		for _, v in ipairs(input) do
			if type(v) == type(proto) then
				table.insert(list, Util.Copy(v))
			end
		end
		return list
	end
	for key, default in pairs(schema) do
		local v = input[key]
		if v ~= nil and type(v) == type(default) then
			if type(default) == "table" then
				out[key] = Util.Sanitize(default, v)
			else
				out[key] = v
			end
		end
	end
	return out
end

function Util.Clamp(n, lo, hi)
	if n < lo then
		return lo
	elseif n > hi then
		return hi
	end
	return n
end

function Util.Lerp(a, b, t)
	return a + (b - a) * t
end

function Util.Round(n, places)
	local mult = 10 ^ (places or 0)
	return math.floor(n * mult + 0.5) / mult
end

-- 95 -> "01:35"; 3700 -> "1:01:40"
function Util.FormatTime(seconds)
	seconds = math.max(0, math.floor(seconds + 0.0001))
	local hours = math.floor(seconds / 3600)
	local minutes = math.floor((seconds % 3600) / 60)
	local secs = seconds % 60
	if hours > 0 then
		return string.format("%d:%02d:%02d", hours, minutes, secs)
	end
	return string.format("%02d:%02d", minutes, secs)
end

function Util.FormatNumber(n)
	local formatted = tostring(math.floor(n + 0.5))
	while true do
		local next, count = formatted:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
		formatted = next
		if count == 0 then
			break
		end
	end
	return formatted
end

function Util.Distance(a, b)
	return (a - b).Magnitude
end

function Util.DistanceXZ(a, b)
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

function Util.Pick(list)
	if #list == 0 then
		return nil
	end
	return list[math.random(1, #list)]
end

function Util.Shuffle(list)
	local out = Util.ShallowCopy(list)
	for i = #out, 2, -1 do
		local j = math.random(i)
		out[i], out[j] = out[j], out[i]
	end
	return out
end

function Util.Id(prefix)
	local bytes = {}
	for i = 1, 6 do
		bytes[i] = string.format("%02x", math.random(0, 255))
	end
	return (prefix or "") .. table.concat(bytes)
end

function Util.Keys(t)
	local keys = {}
	for k in pairs(t) do
		table.insert(keys, k)
	end
	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	return keys
end

-- Bounded wait for a child instance. Returns nil on timeout instead of hanging.
function Util.WaitForChild(parent, name, timeout)
	if not parent then
		return nil
	end
	if timeout then
		return parent:WaitForChild(name, timeout)
	end
	return parent:WaitForChild(name)
end

function Util.SafeRequire(module)
	local ok, result = pcall(require, module)
	if ok then
		return result
	end
	warn("[MRW] Failed to require " .. tostring(module and module:GetFullName()) .. ": " .. tostring(result))
	return nil
end

-- Runs `fn` and returns its result, or nil plus "timeout" if it does not
-- complete within `timeout` seconds. Used for recoverable loading stages.
-- A timed-out task keeps running in the background; its result is ignored.
function Util.RunWithTimeout(fn, timeout)
	local state = { done = false, ok = false, value = nil, err = nil }
	task.spawn(function()
		local ok, value = pcall(fn)
		state.ok = ok
		state.value = value
		state.err = if ok then nil else value
		state.done = true
	end)
	local waited = 0
	local step = 0.05
	while not state.done and waited < timeout do
		task.wait(step)
		waited += step
	end
	if not state.done then
		return nil, "timeout"
	end
	if not state.ok then
		return nil, "error", state.err
	end
	return state.value
end

function Util.Pascal(text)
	return (text:gsub("_", " "):gsub("^%l", string.upper))
end

function Util.Signed(n)
	return n >= 0 and ("+" .. tostring(n)) or tostring(n)
end

return Util
