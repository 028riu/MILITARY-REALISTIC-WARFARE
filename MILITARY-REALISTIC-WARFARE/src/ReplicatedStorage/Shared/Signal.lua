--!nonstrict
-- ============================================================================
--  SIGNAL — lightweight event object used for cross-module communication
--  on both the server and the client.
-- ============================================================================

local Signal = {}
Signal.__index = Signal

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
}

function Signal.new()
	return setmetatable({
		_handlers = {},
	}, Signal)
end

function Signal:Connect(handler)
	assert(type(handler) == "function", "Signal:Connect expects a function")
	local connection = { Connected = true }
	function connection:Disconnect()
		connection.Connected = false
		local handlers = self._handlers
		for i = #handlers, 1, -1 do
			if handlers[i] == connection then
				table.remove(handlers, i)
				break
			end
		end
	end
	function connection:Fire(...)
		if connection.Connected then
			handler(...)
		end
	end
	table.insert(self._handlers, connection)
	return connection
end

function Signal:Once(handler)
	local connection
	connection = self:Connect(function(...)
		connection:Disconnect()
		handler(...)
	end)
	return connection
end

-- Calls every connected handler, isolating errors so one bad listener
-- cannot break the others.
function Signal:Fire(...)
	local handlers = self._handlers
	for i = 1, #handlers do
		local connection = handlers[i]
		if connection.Connected then
			local ok, err = pcall(connection.Fire, connection, ...)
			if not ok then
				warn("[MRW] Signal handler error: " .. tostring(err))
			end
		end
	end
end

function Signal:Wait(timeout)
	local thread = coroutine.running()
	local connection
	connection = self:Connect(function(...)
		connection:Disconnect()
		task.spawn(thread, ...)
	end)
	if timeout then
		task.delay(timeout, function()
			if connection.Connected then
				connection:Disconnect()
				task.spawn(thread, nil)
			end
		end)
	end
	return coroutine.yield()
end

function Signal:Destroy()
	for _, connection in ipairs(self._handlers) do
		connection.Connected = false
	end
	table.clear(self._handlers)
end

return Signal
