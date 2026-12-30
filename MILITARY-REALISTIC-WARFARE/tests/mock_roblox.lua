--!nonstrict
-- ============================================================================
--  mock_roblox.lua — a small Roblox runtime mock for logic tests.
--  Provides: virtual-time `task` scheduler, Instance objects with a parent/
--  child tree, signals, service fakes (Players, DataStoreService,
--  MemoryStoreService, TeleportService, CollectionService, …), Vector3 /
--  CFrame / Color3 / Enum stand-ins and a module loader for the project's
--  Shared + Server modules (sources are injected by run_tests.py).
--
--  This is TEST ONLY code; it is never shipped in the Roblox places.
-- ============================================================================

local Mock = {}
Mock = Mock

-- ------------------------------------------------------------ virtual time --
local clock = 0
local queue = {} -- { t = number, thread = thread, args = {..} }
local WAIT_TOKEN = {}
local WAIT_TIMEOUT_TOKEN = {}

local function schedule(delay, thread, ...)
	table.insert(queue, { t = clock + (delay or 0), thread = thread, args = table.pack(...) })
	table.sort(queue, function(a, b)
		return a.t < b.t
	end)
end

local threadErrors = setmetatable({}, { __mode = "k" })
local function resumeThread(thread, ...)
	local ok, a, b = coroutine.resume(thread, ...)
	if not ok then
		-- Keep the error with the thread instead of aborting the whole run so
		-- a failing test is reported as a failure.
		threadErrors[thread] = a
		return false
	end
	if coroutine.status(thread) == "suspended" then
		if a == WAIT_TOKEN then
			schedule(b, thread)
		elseif a == WAIT_TIMEOUT_TOKEN then
			schedule(b, thread, "timeout")
		end
		-- otherwise the thread is waiting on something else (Signal:Wait) and
		-- will be resumed by the owner of that signal.
	end
end

task = {
	spawn = function(fn, ...)
		if type(fn) == "thread" then
			return resumeThread(fn, ...)
		end
		local thread = coroutine.create(fn)
		resumeThread(thread, ...)
		return thread
	end,
	delay = function(delay, fn)
		local thread = coroutine.create(fn)
		schedule(delay, thread)
		return thread
	end,
	defer = function(fn, ...)
		local thread = coroutine.create(fn)
		schedule(0, thread, ...)
		return thread
	end,
	wait = function(seconds)
		return coroutine.yield(WAIT_TOKEN, seconds or 0)
	end,
	synchronize = function()
		return coroutine.yield(WAIT_TOKEN, 0)
	end,
	desynchronize = function() end,
}

-- Advances virtual time, running everything that becomes due.
function Mock.Advance(seconds)
	local target = clock + seconds
	while #queue > 0 and queue[1].t <= target do
		local item = table.remove(queue, 1)
		clock = item.t
		resumeThread(item.thread, table.unpack(item.args, 1, item.args.n))
	end
	clock = target
end
function Mock.Now()
	return clock
end
function Mock.PendingTasks()
	return #queue
end
-- Lets the test runner hand back threads that called task.wait() directly.
function Mock.Schedule(delay, thread, ...)
	schedule(delay, thread, ...)
end
Mock.WAIT_TOKEN = WAIT_TOKEN
Mock.WAIT_TIMEOUT_TOKEN = WAIT_TIMEOUT_TOKEN
function Mock.ThreadError(thread)
	return threadErrors[thread]
end
function Mock.ClearThreadError(thread)
	threadErrors[thread] = nil
end
-- `os` is read-only in the CLI, so shadow the global with a virtual clock.
os = setmetatable({ clock = function()
	return clock
end }, { __index = os })
warn = function(...)
	print("WARN: " .. table.concat({ ... }, " "))
end
local origTypeof = typeof
typeof = function(v)
	local t = origTypeof(v)
	if t == "table" then
		local mt = getmetatable(v)
		if mt and mt.__mockType then
			return mt.__mockType
		end
	end
	return t
end

-- ------------------------------------------------------------------ math --
local Vector3Lib = {}
local Vector3 = Vector3Lib -- alias used below
Vector3.__index = Vector3
Vector3.__mockType = "Vector3"
local function v3(x, y, z)
	x, y, z = x or 0, y or 0, z or 0
	local magnitude = math.sqrt(x * x + y * y + z * z)
	-- Magnitude and Unit are properties on Roblox Vector3s, so model them as fields.
	local v = { X = x, Y = y, Z = z, Magnitude = magnitude }
	v.Unit = if magnitude > 0
		then setmetatable({ X = x / magnitude, Y = y / magnitude, Z = z / magnitude, Magnitude = 1 }, Vector3)
		else setmetatable({ X = 0, Y = 0, Z = 0, Magnitude = 0 }, Vector3)
	return setmetatable(v, Vector3)
end
Vector3.new = v3
Vector3.zero = v3(0, 0, 0)
Vector3.one = v3(1, 1, 1)
function Vector3.__add(a, b)
	return v3(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
function Vector3.__sub(a, b)
	return v3(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
function Vector3.__mul(a, b)
	if type(a) == "number" then
		return v3(a * b.X, a * b.Y, a * b.Z)
	end
	return v3(a.X * b, a.Y * b, a.Z * b)
end
function Vector3.__div(a, b)
	return v3(a.X / b, a.Y / b, a.Z / b)
end
function Vector3.__unm(a)
	return v3(-a.X, -a.Y, -a.Z)
end
function Vector3.Magnitude(self)
	return self.Magnitude
end
Vector3.__len = Vector3.Magnitude
function Vector3.Unit(self)
	return self.Unit
end
Vector3Lib.__mockType = "Vector3"

local function enumItem(name)
	return { Name = name }
end

local CFrameLib = {}
local CFrame = CFrameLib -- alias used below
CFrame.__index = CFrame
CFrame.__mockType = "CFrame"
-- Minimal rotation model: a CFrame is a position plus a LookVector, and
-- rotations compose by re-rotating the look vector (enough for the server's
-- spread / aim math).
local function rotate(v, rx, ry, rz)
	local x, y, z = v.X, v.Y, v.Z
	if rx ~= 0 then -- pitch
		local c, s2 = math.cos(rx), math.sin(rx)
		y, z = y * c - z * s2, y * s2 + z * c
	end
	if ry ~= 0 then -- yaw
		local c, s2 = math.cos(ry), math.sin(ry)
		x, z = x * c + z * s2, -x * s2 + z * c
	end
	if rz ~= 0 then -- roll
		local c, s2 = math.cos(rz), math.sin(rz)
		x, y = x * c - y * s2, x * s2 + y * c
	end
	return v3(x, y, z)
end
local function cframe(position, look)
	return setmetatable({ Position = position, LookVector = look }, CFrame)
end
function CFrame.new(a, b, c)
	if typeof(a) == "Vector3" and typeof(b) == "Vector3" then
		return cframe(a, (b - a).Unit)
	elseif typeof(a) == "Vector3" then
		return cframe(a, v3(0, 0, -1))
	end
	return cframe(v3(a, b, c), v3(0, 0, -1))
end
CFrame.identity = CFrame.new(0, 0, 0)
function CFrame.Angles(rx, ry, rz)
	return cframe(v3(0, 0, 0), rotate(v3(0, 0, -1), rx or 0, ry or 0, rz or 0))
end
function CFrame.lookAt(pos, target)
	return CFrame.new(pos, target)
end
function CFrame.__mul(a, b)
	if typeof(b) == "Vector3" then
		return a.Position + b
	end
	if typeof(b) == "CFrame" then
		-- apply b's rotation to a's look vector
		local ax, az = a.LookVector.X, a.LookVector.Z
		local yaw = math.atan2(-ax, -az)
		local pitch = math.asin(math.max(-1, math.min(1, a.LookVector.Y)))
		return cframe(a.Position, rotate(b.LookVector, pitch, yaw, 0))
	end
	return a
end
RaycastParams = {
	new = function()
		return { FilterType = enumItem("Exclude"), FilterDescendantsInstances = {}, IgnoreWater = false }
	end,
}

local Color3Lib = {}
local Color3 = Color3Lib -- alias used below
Color3.__index = Color3
Color3.__mockType = "Color3"
function Color3.fromRGB(r, g, b)
	return setmetatable({ R = r / 255, G = g / 255, B = b / 255 }, Color3)
end
Color3.new = Color3.fromRGB

Enum = setmetatable({}, {
	__index = function(_, enumName)
		return setmetatable({}, {
			__index = function(_, itemName)
				return enumItem(itemName)
			end,
		})
	end,
})
UDim2 = { new = function()
	return {}
end, fromScale = function()
	return {}
end, fromOffset = function()
	return {}
end }
UDim = { new = function()
	return {}
end }
BrickColor = { new = function()
	return {}
end }
NumberSequence = { new = function()
	return {}
end }
NumberSequenceKeypoint = { new = function()
	return {}
end }
NumberRange = { new = function()
	return {}
end }
ColorSequence = { new = function()
	return {}
end }
TweenInfo = { new = function()
	return {}
end }
Ray = { new = function()
	return {}
end }

-- ---------------------------------------------------------------- signals --
local Signal = {}
Signal.__index = Signal
local allSignals = setmetatable({}, { __mode = "v" })
local function newSignal()
	local signal = setmetatable({ handlers = {} }, Signal)
	table.insert(allSignals, signal)
	return signal
end
-- Removes every connection (tests call this between cases so handlers from
-- earlier module instances never leak into the next test).
function Mock.DisconnectAll()
	for _, signal in ipairs(allSignals) do
		table.clear(signal.handlers)
	end
end
function Signal:Connect(handler)
	local signal = self
	local connection = { Connected = true }
	function connection:Disconnect()
		self.Connected = false
		for i, h in ipairs(signal.handlers) do
			if h == handler then
				table.remove(signal.handlers, i)
				break
			end
		end
	end
	table.insert(self.handlers, handler)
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
function Signal:Fire(...)
	for _, handler in ipairs(table.clone(self.handlers)) do
		handler(...)
	end
end
function Signal:Wait()
	local thread = coroutine.running()
	local connection
	connection = self:Connect(function(...)
		local args = table.pack(...)
		connection:Disconnect()
		task.defer(function()
			resumeThread(thread, table.unpack(args, 1, args.n))
		end)
	end)
	return coroutine.yield()
end
Mock.Signal = newSignal
Mock.newSignal = newSignal

-- -------------------------------------------------------------- instances --
local CLASS_PARENT = {
	Part = "BasePart", WedgePart = "BasePart", SpawnLocation = "BasePart", BasePart = "PVInstance", PVInstance = "Instance",
	Model = "PVInstance", Folder = "Instance", Script = "LuaSourceContainer", LocalScript = "LuaSourceContainer",
	ModuleScript = "LuaSourceContainer", LuaSourceContainer = "Instance", RemoteEvent = "Instance", RemoteFunction = "Instance",
	BindableEvent = "Instance", Team = "Instance", PointLight = "Instance", SpotLight = "Instance", ParticleEmitter = "Instance",
	Humanoid = "Instance", Motor6D = "Instance", WeldConstraint = "Instance", Explosion = "Instance", Sound = "Instance", SoundGroup = "Instance",
	CornerWedgePart = "BasePart",
}
local tags = setmetatable({}, { __mode = "k" })

local function classNameOf(obj)
	return getmetatable(obj).__className
end

-- Parent assignment (also triggered by `obj.Parent = x`, see __newindex below)
local function setParent(child, parent)
	child:Destroy()
	rawset(child, "Parent", parent)
	if parent then
		table.insert(parent.children, child)
	end
	return child
end

local InstanceMethods = {}
local Instance = InstanceMethods -- alias used by the method definitions below
Instance.__index = Instance
Instance.__mockType = "Instance"

local function new(className, name)
	local obj = { Name = name or className, Parent = nil, children = {}, attributes = {} }
	local class = {}
	-- Roblox-style indexing: methods first, then a direct child with that name.
	class.__index = function(obj, key)
		local method = InstanceMethods[key]
		if method ~= nil then
			return method
		end
		for _, child in ipairs(obj.children) do
			if child.Name == key then
				return child
			end
		end
		return nil
	end
	class.__className = className
	class.__mockType = "Instance"
	class.__newindex = function(obj, key, value)
		if key == "Parent" then
			setParent(obj, value)
		else
			rawset(obj, key, value)
		end
	end
	setmetatable(obj, class)
	-- convenience signals for classes that have them
	if className == "RemoteEvent" then
		obj.OnServerEvent = newSignal()
		obj.OnClientEvent = newSignal()
	elseif className == "BindableEvent" then
		obj.Event = newSignal()
	elseif className == "Players" then
		obj.PlayerAdded = newSignal()
		obj.PlayerRemoving = newSignal()
	elseif className == "TeleportService" then
		obj.TeleportInitFailed = newSignal()
	elseif className == "Player" then
		obj.CharacterAdded = newSignal()
		obj.CharacterRemoving = newSignal()
	elseif className == "Humanoid" then
		obj.Died = newSignal()
		obj.HealthChanged = newSignal()
		obj.MoveToFinished = newSignal()
	end
	return obj
end
Mock.newInstance = new

function Instance:IsA(className)
	local current = classNameOf(self)
	while current do
		if current == className then
			return true
		end
		current = CLASS_PARENT[current]
	end
	return false
end
function Instance:GetClassName()
	return classNameOf(self)
end
function Instance:FindFirstChild(name)
	for _, child in ipairs(self.children) do
		if child.Name == name then
			return child
		end
	end
	return nil
end
function Instance:WaitForChild(name, timeout)
	local found = self:FindFirstChild(name)
	if found then
		return found
	end
	if timeout then
		return nil
	end
	error("WaitForChild('" .. tostring(name) .. "') on " .. self.Name .. " (not present in mock)")
end
function Instance:FindFirstChildOfClass(className)
	for _, child in ipairs(self.children) do
		if child:IsA(className) then
			return child
		end
	end
	return nil
end
function Instance:FindFirstChildWhichIsA(className)
	return self:FindFirstChildOfClass(className)
end
function Instance:FindFirstAncestorOfClass(className)
	local node = self.Parent
	while node do
		if node:IsA(className) then
			return node
		end
		node = node.Parent
	end
	return nil
end
function Instance:GetChildren()
	return table.clone(self.children)
end
function Instance:GetDescendants()
	local out = {}
	local function walk(node)
		for _, child in ipairs(node.children) do
			table.insert(out, child)
			walk(child)
		end
	end
	walk(self)
	return out
end
function Instance:IsDescendantOf(ancestor)
	local node = self.Parent
	while node do
		if node == ancestor then
			return true
		end
		node = node.Parent
	end
	return false
end
function Instance:ClearAllChildren()
	table.clear(self.children)
end
function Instance:Destroy()
	if self.Parent then
		local siblings = self.Parent.children
		for i, sibling in ipairs(siblings) do
			if sibling == self then
				table.remove(siblings, i)
				break
			end
		end
		self.Parent = nil
	end
end
function Instance:SetAttribute(key, value)
	self.attributes[key] = value
end
function Instance:GetAttribute(key)
	return self.attributes[key]
end
function Instance:GetAttributes()
	return table.clone(self.attributes)
end
function Instance:PivotTo(cf)
	self.CFrame = cf
end
function Instance:GetPropertyChangedSignal()
	return newSignal()
end
function Instance:GetFullName()
	local parts = {}
	local node = self
	while node do
		table.insert(parts, 1, node.Name)
		node = node.Parent
	end
	return table.concat(parts, ".")
end
Mock.setParent = function(child, parent)
	return setParent(child, parent)
end

-- Remote behaviours
function Instance:FireServer(...)
	if self.OnServerEvent then
		self.OnServerEvent:Fire(Mock.CurrentPlayer, ...)
	end
end
function Instance:FireClient(player, ...)
	self.firedClients = self.firedClients or {}
	table.insert(self.firedClients, { player = player, args = table.pack(...) })
	if self.OnClientEvent then
		self.OnClientEvent:Fire(...)
	end
end
function Instance:FireAllClients(...)
	self.firedAll = self.firedAll or {}
	table.insert(self.firedAll, table.pack(...))
	if self.OnClientEvent then
		self.OnClientEvent:Fire(...)
	end
end
function Instance:InvokeServer(...)
	if self.OnServerInvoke then
		return self.OnServerInvoke(Mock.CurrentPlayer, ...)
	end
	return nil
end
function Instance:Play() end
function Instance:MoveTo() end
function Instance:TakeDamage(amount)
	self.Health = math.max(0, self.Health - amount)
	if self.Died and self.Health <= 0 then
		self.Died:Fire()
	end
end
function Instance:MoveTo()
	if self.MoveToFinished then
		task.defer(function()
			self.MoveToFinished:Fire()
		end)
	end
end

Mock.tags = tags

-- --------------------------------------------------------------- services --
local services = {}
local function register(name, service)
	services[name] = service
	return service
end

-- ---------------------------------------------------------------- players --
local Players = register("Players", new("Players", "Players"))
Players.CharacterAutoLoads = true
function Players:GetPlayers()
	return table.clone(self.children)
end
function Players:GetPlayerByUserId(userId)
	for _, player in ipairs(self.children) do
		if player.UserId == userId then
			return player
		end
	end
	return nil
end
function Players:CreateLocalPlayer()
	return nil
end
function Players:GetPlayerFromCharacter(character)
	for _, player in ipairs(self.children) do
		if player.Character == character then
			return player
		end
	end
	return nil
end
function Mock.NewPlayer(userId, name)
	local player = new("Player", name)
	player.UserId = userId
	player.Name = name
	player.Character = nil
	player.Parent = nil
	player.Kicked = nil
	function player:Kick(reason)
		self.Kicked = reason or "kicked"
		self:Destroy()
	end
	function player:LoadCharacter()
		local character = new("Model", "Model")
		local root = new("Part", "HumanoidRootPart")
		root.Position = v3(0, 3, 0)
		root.CFrame = CFrame.new(0, 3, 0)
		local head = new("Part", "Head")
		head.Position = v3(0, 4.6, 0)
		head.CFrame = CFrame.new(0, 4.6, 0)
		local humanoid = new("Humanoid", "Humanoid")
		humanoid.Health = 100
		humanoid.MaxHealth = 100
		setParent(root, character)
		setParent(head, character)
		setParent(humanoid, character)
		character.PrimaryPart = root
		setParent(character, Mock.workspace)
		self.Character = character
		return character
	end
	function player:GetJoinData()
		return { TeleportData = self.TeleportData }
	end
	function player:GetNetworkPing()
		return 0.05
	end
	setParent(player, Players)
	Mock.pendingPlayerAdded = true
	return player
end
function Mock.JoinPlayer(player)
	-- As on Roblox: the Player is parented to Players, then PlayerAdded fires.
	setParent(player, Players)
	Players.PlayerAdded:Fire(player)
end

-- --------------------------------------------------------------- services --
local workspace = new("Workspace", "Workspace")
Mock.workspace = workspace
function workspace:FindFirstChildWhichIsA(className)
	for _, child in ipairs(self:GetDescendants()) do
		if child:IsA(className) then
			return child
		end
	end
	return nil
end
function workspace:Raycast()
return Mock.RaycastResult
end
register("Workspace", workspace)

local CollectionService = register("CollectionService", new("CollectionService", "CollectionService"))
function CollectionService:GetTagged(tag)
		local out = {}
		for obj, list in pairs(Mock.tags) do
			if table.find(list, tag) then
				table.insert(out, obj)
			end
		end
		return out
end
function CollectionService:HasTag(obj, tag)
		local list = Mock.tags[obj]
		return list ~= nil and table.find(list, tag) ~= nil
end
function CollectionService:AddTag(obj, tag)
		local list = Mock.tags[obj]
		if not list then
			list = {}
			Mock.tags[obj] = list
		end
		if not table.find(list, tag) then
			table.insert(list, tag)
		end
end
function CollectionService:RemoveTag(obj, tag)
		local list = Mock.tags[obj]
		if list then
			local i = table.find(list, tag)
			if i then
				table.remove(list, i)
			end
		end
end
function CollectionService:GetInstanceAddedSignal()
	return newSignal()
end
function CollectionService:GetInstanceRemovedSignal()
	return newSignal()
end
workspace = workspace

local RunService = register("RunService", new("RunService", "RunService"))
RunService.Studio = false
function RunService:IsStudio()
	return self.Studio
end
function RunService:IsServer()
	return true
end
function RunService:IsClient()
	return false
end
RunService.Heartbeat = newSignal()
RunService.RenderStepped = newSignal()
RunService.Stepped = newSignal()

-- DataStore fakes (shared per name so "persistence" is observable)
local dataStores = {}
Mock.dataStores = dataStores
Mock.dataStoreFail = false
local DataStoreService = register("DataStoreService", new("DataStoreService", "DataStoreService"))
function DataStoreService:GetDataStore(name)
	local store = dataStores[name]
	if not store then
		store = { data = {}, writes = 0, reads = 0 }
		function store:GetAsync(key)
			if Mock.dataStoreFail then
				error("simulated DataStore outage")
			end
			self.reads += 1
			return self.data[key]
		end
		function store:SetAsync(key, value)
			if Mock.dataStoreFail then
				error("simulated DataStore outage")
			end
			self.writes += 1
			self.data[key] = table.clone(value)
		end
		function store:UpdateAsync(key, transform)
			local current = self.data[key]
			local new = transform(current)
			if new ~= nil then
				self.data[key] = new
			end
			return new
		end
		dataStores[name] = store
	end
	return store
end

-- MemoryStore SortedMap fake with Roblox-like semantics
local sortedMaps = {}
Mock.sortedMaps = sortedMaps
local MemoryStoreService = register("MemoryStoreService", new("MemoryStoreService", "MemoryStoreService"))
function MemoryStoreService:GetSortedMap(name)
	local map = sortedMaps[name]
	if not map then
		map = { items = {}, ops = { reads = 0, writes = 0, ranges = 0 } }
		function map:GetAsync(key)
			self.ops.reads += 1
			local item = self.items[key]
			return item and table.clone(item.value) or nil
		end
		function map:SetAsync(key, value, expiration, sortKey)
			self.ops.writes += 1
			self.items[key] = { value = table.clone(value), sortKey = sortKey or key }
			return true
		end
		function map:UpdateAsync(key, transform)
			self.ops.writes += 1
			local item = self.items[key]
			local result = transform(item and table.clone(item.value) or nil)
			if result == nil then
				self.items[key] = nil
			else
				self.items[key] = { value = table.clone(result), sortKey = item and item.sortKey or key }
			end
			return table.clone(result)
		end
		function map:RemoveAsync(key)
			self.items[key] = nil
		end
		function map:GetSizeAsync()
			local n = 0
			for _ in pairs(self.items) do
				n += 1
			end
			return n
		end
		function map:GetRangeAsync(direction, count)
			self.ops.ranges += 1
			local list = {}
			for key, item in pairs(self.items) do
				table.insert(list, { key = key, value = table.clone(item.value), sortKey = item.sortKey })
			end
			table.sort(list, function(a, b)
				if a.sortKey == b.sortKey then
					return a.key < b.key
				end
				return a.sortKey < b.sortKey
			end)
			if direction == Enum.SortDirection.Descending then
				local reversed = {}
				for i = #list, 1, -1 do
					table.insert(reversed, list[i])
				end
				list = reversed
			end
			local out = {}
			for i = 1, math.min(count, #list) do
				table.insert(out, { key = list[i].key, value = list[i].value })
			end
			return out
		end
		sortedMaps[name] = map
	end
	return map
end

-- TeleportService fake that records every reservation / teleport
local TeleportService = register("TeleportService", new("TeleportService", "TeleportService"))
TeleportService.calls = { reserves = {}, teleports = {}, fail = false }
function TeleportService:ReserveServer(placeId)
	if self.fail then
		error("simulated ReserveServer failure")
	end
	local code = "RESERVED" .. tostring(#self.calls.reserves + 1)
	table.insert(self.calls.reserves, { placeId = placeId, code = code })
	return code
end
function TeleportService:TeleportAsync(placeId, players, options)
	table.insert(self.calls.teleports, { placeId = placeId, players = table.clone(players), options = options })
	return options
end
function TeleportService:TeleportToPrivateServer(placeId, code, players)
	table.insert(self.calls.teleports, { placeId = placeId, players = table.clone(players), code = code })
end
function TeleportService:GetPlayerPlaceInstanceAsync()
	return { PlaceId = 0, InstanceId = "mock" }
end
TeleportOptions = { new = function()
	return { SetTeleportData = function(self, data)
		self.TeleportData = data
	end }
end }

local HttpService = register("HttpService", new("HttpService", "HttpService"))
local guid = 0
function HttpService:GenerateGUID()
	guid += 1
	return string.format("guid-%08d-0000-0000-0000-000000000000", guid)
end

local TweenService = register("TweenService", new("TweenService", "TweenService"))
function TweenService:Create()
	local tween = { Completed = newSignal() }
	function tween:Play()
		task.defer(function()
			tween.Completed:Fire()
		end)
	end
	function tween:Cancel() end
	return tween
end

for _, name in ipairs({ "Teams", "SoundService", "Lighting", "StarterGui", "ServerStorage", "ServerScriptService", "ReplicatedFirst", "StarterPlayer", "StarterPlayerScripts", "GuiService", "UserInputService", "ContentProvider", "PathfindingService", "Stats" }) do
	register(name, new("Folder", name))
end

game = setmetatable({}, {
	__index = function(_, key)
		if key == "GetService" then
			return function(_, name)
				local service = services[name]
				if not service then
					error("mock service not registered: " .. tostring(name))
				end
				return service
			end
		elseif key == "BindToClose" then
			return function(_, fn)
				table.insert(Mock.bindToClose, fn)
			end
		elseif key == "IsLoaded" then
			return function()
				return true
			end
		end
		return services[key]
	end,
})
Mock.bindToClose = {}
Mock.services = services

-- ReplicatedStorage with Shared modules + Remotes folder (sources injected)
local ReplicatedStorage = register("ReplicatedStorage", new("ReplicatedStorage", "ReplicatedStorage"))
local Shared = setParent(new("Folder", "Shared"), ReplicatedStorage)
local Remotes = setParent(new("Folder", "Remotes"), ReplicatedStorage)
local ServerFolder = setParent(new("Folder", "Server"), services.ServerScriptService)
local MatchFolder = setParent(new("Folder", "Match"), ServerFolder)
Mock.ReplicatedStorage = ReplicatedStorage
Mock.Shared = Shared
Mock.Remotes = Remotes
Mock.ServerFolder = ServerFolder
Mock.MatchFolder = MatchFolder

-- ---------------------------------------------------------- module loader --
local moduleCache = {}
local function instanceForPath(path)
	-- path like "ReplicatedStorage/Shared/Config" or "ServerScriptService/Server/Match/CombatService"
	local parent, name = path:match("^(.*)/([^/]+)$")
	local folder = Mock.Folders[parent]
	if not folder then
		error("no mock folder registered for " .. tostring(parent))
	end
	local inst = folder:FindFirstChild(name)
	if not inst then
		inst = setParent(new("ModuleScript", name), folder)
	end
	return inst
end

local function loadModule(inst)
	if moduleCache[inst] then
		return moduleCache[inst]
	end
	local source = inst.Source
	if not source then
		error("module has no source: " .. inst:GetFullName())
	end
	local previousScript = script
	script = inst
	local chunk, err = loadstring(source, "=" .. inst.Name)
	if not chunk then
		error(err)
	end
	-- Modules run with an explicit environment that chains to the main chunk's
	-- globals. (Luau's CLI keeps a separate read-only `_G`, and chunks loaded
	-- through loadstring do not always observe globals that were assigned later,
	-- so the environment is pinned here instead.)
	setfenv(chunk, setmetatable({}, { __index = Mock.Env or getfenv() }))
	local ok, result = pcall(chunk)
	script = previousScript
	if not ok then
		error("error loading " .. inst.Name .. ": " .. tostring(result), 0)
	end
	moduleCache[inst] = result
	return result
end
require = function(inst)
	if type(inst) == "string" then
		error("string requires are not supported in the mock")
	end
	return loadModule(inst)
end

-- Registers the source tree so `script.Parent:WaitForChild(...)` resolves.
function Mock.LoadSources(sources)
	Mock.Folders = {
		["ReplicatedStorage/Shared"] = Shared,
		["ServerScriptService/Server"] = ServerFolder,
		["ServerScriptService/Server/Match"] = MatchFolder,
	}
	for path, source in pairs(sources) do
		local inst = instanceForPath(path)
		inst.Source = source
	end
	local placeSettings = setParent(new("ModuleScript", "PlaceSettings"), Shared)
	placeSettings.Source = 'return { Role = "Lobby" }'
	local function makeRemote(className, name)
		local r = new(className, name)
		setParent(r, Remotes)
		return r
	end
	for _, name in ipairs({ "RE_Profile", "RE_Notice", "RE_PartyUpdate", "RE_MatchmakingState", "RE_MatchState", "RE_MatchEvent", "RE_FireFX", "RE_Results", "RE_AutoAction", "RE_Boot", "RE_ProfileAction", "RE_PartyAction", "RE_MatchmakingAction", "RE_GameAction", "RE_Settings" }) do
		makeRemote("RemoteEvent", name)
	end
	for _, name in ipairs({ "RF_GetBootstrap", "RF_Ping" }) do
		makeRemote("RemoteFunction", name)
	end
	Mock.Remote = function(name)
		return Remotes:FindFirstChild(name)
	end
end
Mock.Libs = { Vector3 = Vector3Lib, CFrame = CFrameLib, Color3 = Color3Lib, Instance = { new = new }, workspace = workspace }

-- Drops every cached require() result so the next test starts with fresh module state.
function Mock.ResetModules()
	table.clear(moduleCache)
end

return Mock
