-- Run from oxide-logger with Lua 5.4: lua tests/server_errors.lua
-- The server side: captured errors keep their os.time() timestamp, and SafeCall runs plain
-- functions and the funcref tables other resources pass through the export.
local checks = 0
local function check(value, message)
    assert(value, message)
    checks = checks + 1
end

local OS_TIME = 1700000000
local realOsTime = os.time
local cloudCalls, emitted = 0, {}

function GetResourceState() return 'missing' end
function GetCloudTimeAsInt()
    cloudCalls = cloudCalls + 1
    return 1
end

local realPrint = print
print = function() end
dofile('config/config.lua')
dofile('shared/init.lua')
print = realPrint

local noSink = { Emit = function() end }
ConsoleSink = { Emit = function(entry) emitted[#emitted + 1] = entry end }
FileSink, DiscordSink, FivemanageSink = noSink, noSink, noSink
dofile('server/error_capture.lua')
dofile('server/core.lua')

---A table shaped like a FiveM funcref: called through __call, indexing it errors.
local function funcref(fn)
    return setmetatable({}, {
        __index = function() error('Cannot index a funcref', 2) end,
        __call = function(_, ...) return fn(...) end,
    })
end

local function reset()
    emitted = {}
    ErrorCapture.Clear()
end

-- Captured errors on the server use os.time(), never GetCloudTimeAsInt.
reset()
os.time = function() return OS_TIME end
Logger.CaptureError('oxide-test', 'server boom', 'tb')
local stored = ErrorCapture.GetAll()
check(#stored == 1 and stored[1].timestamp == OS_TIME, 'the server ring timestamp comes from os.time()')
check(cloudCalls == 0, 'the server never reads GetCloudTimeAsInt')
check(#emitted == 1 and emitted[1].category == 'error' and emitted[1].timestamp == OS_TIME, 'the captured error is logged with an os.time() timestamp')
os.time = realOsTime

-- SafeCall with a plain function still works.
reset()
check(Logger.SafeCall(function() return 'plain' end, 'oxide-test') == 'plain', 'SafeCall returns a plain function result')

-- SafeCall with a callable table that returns a value.
reset()
check(Logger.SafeCall(funcref(function() return 'from export' end), 'oxide-test') == 'from export', 'SafeCall runs a callable table and returns its result')
check(#emitted == 0 and #ErrorCapture.GetAll() == 0, 'a callable table that succeeds captures nothing')

-- SafeCall with a callable table that errors.
reset()
local result = Logger.SafeCall(funcref(function() error('LOGGER-TEST-CALLABLE') end), 'oxide-test', 'spawn')
check(result == nil, 'SafeCall returns nil when a callable table errors')
stored = ErrorCapture.GetAll()
check(#stored == 1 and stored[1].error:find('LOGGER-TEST-CALLABLE', 1, true), 'the callable table error is captured in the ring')
check(type(stored[1].traceback) == 'string' and stored[1].traceback:find('stack traceback', 1, true), 'the captured entry carries a traceback')
check(#emitted == 1 and emitted[1].category == 'error' and emitted[1].levelName == 'FATAL', 'the callable table error is logged as a FATAL error')

-- SafeCall with values it cannot call.
reset()
local ran = false
local notCallable = setmetatable({}, { __index = function() ran = true end })
check(Logger.SafeCall(notCallable, 'oxide-test') == nil, 'SafeCall returns nil for a table without __call')
check(Logger.SafeCall({}, 'oxide-test') == nil, 'SafeCall returns nil for a plain table')
check(Logger.SafeCall(42, 'oxide-test') == nil and Logger.SafeCall(nil, 'oxide-test') == nil, 'SafeCall returns nil for a number or nil')
check(not ran and #emitted == 0 and #ErrorCapture.GetAll() == 0, 'a value it cannot call runs and captures nothing')

realPrint(('server_errors: %d checks passed'):format(checks))
