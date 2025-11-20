--!strict

export type PoolOptions<T> = {
	template: T & Instance,
	prewarm: number?,
	autoExpand: boolean?,
	maxSize: number?,
	reset: ((object: T) -> ())?,
	onAcquire: ((object: T) -> ())?,
	onRelease: ((object: T) -> ())?,
	parent: Instance?,
}

export type Pool<T> = {
	template: T & Instance,
	autoExpand: boolean,
	maxSize: number,
	resetFn: ((T) -> ())?,
	acquireFn: ((T) -> ())?,
	releaseFn: ((T) -> ())?,
	parent: Instance,

	available: {T},
	inUse: {[T]: boolean},
	
	_createInstance: (self: Pool<T>) -> T,
	acquire: (self: Pool<T>) -> T,
	release: (self: Pool<T>, object: T) -> (),
	clear: (self: Pool<T>) -> (),
	getAvailableCount: (self: Pool<T>) -> number,
	getInUseCount: (self: Pool<T>) -> number,
}

local PoolClass = {}
PoolClass.__index = PoolClass

---------------------------------------------------------------------
-- PRIVATE :: CREATE INSTANCE
---------------------------------------------------------------------
function PoolClass._createInstance<T>(self: Pool<T>): T
	local clone: T & Instance = self.template:Clone()
	clone.Parent = self.parent
	clone:SetAttribute("IsPooledObject", true)

	if self.resetFn then
		self.resetFn(clone :: T)
	end

	return clone :: T
end

---------------------------------------------------------------------
-- PUBLIC API :: ACQUIRE
---------------------------------------------------------------------
function PoolClass.acquire<T>(self: Pool<T>): T
	local obj = table.remove(self.available)

	if not obj then
		if not self.autoExpand and self:getInUseCount() >= self.maxSize then
			error(`ObjectPooler: pool size exceeded for {self.template.Name}`)
		end

		obj = self:_createInstance()
	end

	self.inUse[obj :: T] = true 

	if self.acquireFn then
		self.acquireFn(obj :: T)
	end

	return obj :: T
end

---------------------------------------------------------------------
-- PUBLIC API :: RELEASE
---------------------------------------------------------------------
function PoolClass.release<T>(self: Pool<T>, object: T & Instance)
	if not self.inUse[object] then
		warn("ObjectPooler: Attempted to release object not in use:", object)
		return
	end

	self.inUse[object] = nil

	if self.resetFn then
		self.resetFn(object)
	end

	if self.releaseFn then
		self.releaseFn(object)
	end

	object.Parent = self.parent
	table.insert(self.available, object)
end

---------------------------------------------------------------------
-- PUBLIC API :: CLEAR POOL
---------------------------------------------------------------------
function PoolClass.clear<T>(self: Pool<T & Instance>)
	for _, obj in self.available do
		obj:Destroy()
	end
	for obj, _ in self.inUse do
		obj:Destroy()
	end

	table.clear(self.available)
	table.clear(self.inUse)
end

---------------------------------------------------------------------
-- GETTERS
---------------------------------------------------------------------
function PoolClass.getAvailableCount<T>(self: Pool<T>): number
	return #self.available
end

function PoolClass.getInUseCount<T>(self: Pool<T>): number
	local count = 0
	for _ in self.inUse do
		count += 1
	end
	return count
end

---------------------------------------------------------------------
-- CONSTRUCTOR
---------------------------------------------------------------------
local ObjectPooler = {}

function ObjectPooler.new<T>(options: PoolOptions<T>): Pool<T>
	local parent: Instance = options.parent or Instance.new("Folder")
	parent.Name = `{options.template.Name}_Pool`

	local self = {
		template = options.template,
		autoExpand = (options.autoExpand ~= false),
		maxSize = options.maxSize or math.huge,
		resetFn = options.reset,
		acquireFn = options.onAcquire,
		releaseFn = options.onRelease,
		parent = parent,

		available = {},
		inUse = {},
	} :: any

	setmetatable(self, PoolClass)

	-- Prewarm
	if options.prewarm and options.prewarm > 0 then
		for _ = 1, options.prewarm do
			table.insert(self.available, self:_createInstance())
		end
	end

	return self
end

return ObjectPooler
