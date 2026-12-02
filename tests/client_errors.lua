-- Run from oxide-logger with Lua 5.4: lua tests/client_errors.lua
-- The client side as FiveM runs it, with no os library: CaptureError stores the error with a
-- unix timestamp from GetCloudTimeAsInt and forwards it to the server, and SafeCall runs plain
-- functions and the funcref tables other resources pass through the export. A funcref that fails
-- without a message is captured with the resource named.
local checks = 0
local function check(value, message)
    assert(value, message)
    checks = checks + 1
end

local CLOUD_TIME = 1764633600
local cloudCalls, sent = 0, {}

function GetResourceState() return 'missing' end
function GetCloudTimeAsInt()
    cloudCalls = cloudCalls + 1
    return CLOUD_TIME
end
function TriggerServerEvent(name, payload) sent[#sent + 1] = { name = name, payload = payload } end
function exports() end
local invoking = nil
function GetInvokingResource() return invoking end

local realPrint, realOs = print, os
print = function() end
os = nil
dofile('config/config.lua')
dofile('shared/init.lua')
dofile('client/error_capture.lua')
dofile('client/core.lua')
dofile('client/main.lua')
print = realPrint

---A table shaped like a FiveM funcref: called through __call, indexing it errors.
local function funcref(fn)
    return setmetatable({}, {
        __index = function() error('Cannot index a funcref', 2) end,
        __call = function(_, ...) return fn(...) end,
    })
end

local function reset()
    sent = {}
    ClientErrorCapture.Clear()
end

-- CaptureError on the client no longer touches os.
reset()
local ok, err = pcall(Logger.CaptureError, 'oxide-test', 'client boom', 'tb')
check(ok, 'client CaptureError runs without os: ' .. tostring(err))
local stored = ClientErrorCapture.GetAll()
check(#stored == 1, 'client CaptureError stores the error in the ring')
check(stored[1].timestamp == CLOUD_TIME, 'the stored timestamp is GetCloudTimeAsInt unix seconds')
check(math.type(stored[1].timestamp) == 'integer', 'the stored timestamp is an integer')
check(cloudCalls == 1, 'GetCloudTimeAsInt is read once per entry')
check(#sent == 1 and sent[1].name == 'oxide-logger:client:error', 'the error is forwarded to the server')
check(sent[1].payload.error == 'client boom' and sent[1].payload.resource == 'oxide-test', 'the forwarded payload carries resource and error')

ClientErrorCapture.Push({ timestamp = 42 })
check(ClientErrorCapture.GetRecent(1)[1].timestamp == 42, 'an entry with a timestamp keeps it')

-- SafeCall with a plain function still works.
reset()
check(Logger.SafeCall(function() return 'plain' end, 'oxide-test') == 'plain', 'SafeCall returns a plain function result')

-- SafeCall with a callable table that returns a value.
reset()
check(Logger.SafeCall(funcref(function() return 'from export' end), 'oxide-test') == 'from export', 'SafeCall runs a callable table and returns its result')
check(#sent == 0 and #ClientErrorCapture.GetAll() == 0, 'a callable table that succeeds captures nothing')

-- SafeCall with a callable table that errors.
reset()
local result = Logger.SafeCall(funcref(function() error('LOGGER-TEST-CALLABLE') end), 'oxide-test', 'spawn')
check(result == nil, 'SafeCall returns nil when a callable table errors')
stored = ClientErrorCapture.GetAll()
check(#stored == 1 and stored[1].error:find('LOGGER-TEST-CALLABLE', 1, true), 'the callable table error is captured in the ring')
check(stored[1].resource == 'oxide-test' and stored[1].timestamp == CLOUD_TIME, 'the captured entry carries resource and timestamp')
check(type(stored[1].traceback) == 'string' and stored[1].traceback:find('stack traceback', 1, true), 'the captured entry carries a traceback')
check(#sent == 1 and sent[1].name == 'oxide-logger:client:error' and sent[1].payload.error:find('LOGGER-TEST-CALLABLE', 1, true), 'the callable table error is forwarded to the server')

local function fallback(resource)
    return ("A function passed to SafeCall from %s failed. Its error is in that resource's own console (F8 on the client)."):format(resource)
end

-- A function from another resource that fails: FiveM raises error() with no value in the caller.
-- It also moves the invoking resource while it runs, so a name read inside the handler would be wrong.
local function failingWithoutMessage()
    return funcref(function()
        invoking = 'resource-inside-the-call'
        error()
    end)
end

-- SafeCall keeps a string error message exactly as it was.
reset()
Logger.SafeCall(funcref(function() error('LOGGER-TEST-EXACT', 0) end), 'oxide-test')
check(ClientErrorCapture.GetAll()[1].error == 'LOGGER-TEST-EXACT', 'a string error message is unchanged in the ring')
check(sent[1].payload.error == 'LOGGER-TEST-EXACT', 'a string error message is forwarded unchanged')

-- SafeCall with a function that fails without a message names the given resource.
reset()
invoking = 'caller-res'
check(Logger.SafeCall(failingWithoutMessage(), 'oxide-test', 'spawn') == nil, 'SafeCall returns nil when the error is nil')
stored = ClientErrorCapture.GetAll()
check(#stored == 1 and stored[1].resource == 'oxide-test' and stored[1].error == fallback('oxide-test'), 'a nil error is captured with the given resource named')
check(stored[1].traceback:sub(1, 20) == 'nil\nstack traceback:', 'a nil error keeps the traceback as it was')
check(#sent == 1 and sent[1].payload.error == fallback('oxide-test'), 'a nil error is forwarded with the given resource named')

-- Without a resource it names the resource that called SafeCall, read when SafeCall started.
reset()
invoking = 'caller-res'
Logger.SafeCall(failingWithoutMessage())
stored = ClientErrorCapture.GetAll()
check(stored[1].resource == 'unknown' and stored[1].error == fallback('caller-res'), 'a nil error without a resource names the caller of SafeCall')

reset()
invoking = nil
Logger.SafeCall(failingWithoutMessage(), '')
check(ClientErrorCapture.GetAll()[1].error == fallback('unknown'), 'a nil error with no resource and no caller names unknown')

-- SafeCall with values it cannot call.
reset()
local ran = false
local notCallable = setmetatable({}, { __index = function() ran = true end })
check(Logger.SafeCall(notCallable, 'oxide-test') == nil, 'SafeCall returns nil for a table without __call')
check(Logger.SafeCall({}, 'oxide-test') == nil, 'SafeCall returns nil for a plain table')
check(Logger.SafeCall('text', 'oxide-test') == nil and Logger.SafeCall(nil, 'oxide-test') == nil, 'SafeCall returns nil for a string or nil')
check(not ran and #sent == 0 and #ClientErrorCapture.GetAll() == 0, 'a value it cannot call runs and captures nothing')

os = realOs
realPrint(('client_errors: %d checks passed'):format(checks))
