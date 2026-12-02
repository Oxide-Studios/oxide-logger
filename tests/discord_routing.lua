-- Run from oxide-logger with Lua 5.4: lua tests/discord_routing.lua
-- Which Discord webhook each entry is posted to: per-category keys, the 'default' fallback, an
-- empty key that disables its category, and captured errors (category 'error') reaching the
-- 'errors' webhook the config documents. Covers every path that emits an error: server
-- CaptureError and SafeCall, client errors and logs forwarded over net events, and plain
-- Error/Fatal calls.
local checks = 0
local function check(value, message)
    assert(value, message)
    checks = checks + 1
end

local timers, posts, netHandlers = {}, {}, {}

function GetResourceState() return 'missing' end
function SetTimeout(_, fn) timers[#timers + 1] = fn end
function RegisterNetEvent(name, fn) netHandlers[name] = fn end
function PerformHttpRequest(url, cb)
    posts[#posts + 1] = url
    cb(204, '', {})
end
json = { encode = function() return '{}' end }

local realPrint = print
print = function() end
dofile('config/config.lua')
dofile('shared/init.lua')
print = realPrint

local noSink = { Emit = function() end }
ConsoleSink, FileSink, FivemanageSink = noSink, noSink, noSink

Config.Discord.Enabled = true
dofile('server/sinks/discord.lua')
dofile('server/error_capture.lua')
dofile('server/core.lua')
dofile('server/netevents.lua')

check(Config.Discord.MinLevel == 'warn', 'the shipped Discord MinLevel is warn')

local ERRORS, DEFAULT, SECURITY, ERROR = 'https://hook/errors', 'https://hook/default', 'https://hook/security', 'https://hook/error'

---Posts the URLs an emit sends to, with Config.Discord.Webhooks set to hooks.
local function route(hooks, emit)
    Config.Discord.Webhooks = hooks
    posts = {}
    emit()
    while #timers > 0 do table.remove(timers, 1)() end
    return posts
end

local function only(list, url, message)
    check(#list == 1 and list[1] == url, message .. ' (posted to ' .. table.concat(list, ', ') .. ')')
end

local function none(list, message)
    check(#list == 0, message .. ' (posted to ' .. table.concat(list, ', ') .. ')')
end

local function captured() Logger.CaptureError('oxide-test', 'boom', 'traceback') end

-- Captured errors log under 'error'; the 'errors' webhook receives them when it is set.
only(route({ default = '', errors = ERRORS }, captured), ERRORS, "'error' with errors set goes to errors")
only(route({ default = DEFAULT, errors = ERRORS }, captured), ERRORS, "errors wins over default for 'error'")
only(route({ default = DEFAULT, errors = '' }, captured), DEFAULT, "'error' with errors = '' goes to default")
only(route({ default = DEFAULT }, captured), DEFAULT, "'error' with errors missing goes to default")
only(route({ default = DEFAULT, errors = false }, captured), DEFAULT, "'error' with errors = false goes to default")
none(route({ default = '', errors = '' }, captured), "'error' with neither set is dropped")
none(route({}, captured), "'error' with no webhooks at all is dropped")

-- An explicit Webhooks.error keeps its exact-key meaning: a URL wins, '' disables the category.
only(route({ default = DEFAULT, errors = ERRORS, error = ERROR }, captured), ERROR, 'explicit Webhooks.error wins')
none(route({ default = DEFAULT, errors = ERRORS, error = '' }, captured), "explicit Webhooks.error = '' still disables 'error'")

-- A category literally named 'errors' still routes by its own key.
local function pluralError() Logger.Error('oxide-test', 'errors', 'plural') end
only(route({ default = DEFAULT, errors = ERRORS }, pluralError), ERRORS, "category 'errors' routes to errors")
none(route({ default = DEFAULT, errors = '' }, pluralError), "category 'errors' with errors = '' is dropped as before")

-- Other categories route exactly as before the fix.
local function security() Logger.Warn('oxide-test', 'security', 'flagged') end
only(route({ default = DEFAULT, security = SECURITY, errors = ERRORS }, security), SECURITY, "'security' goes to security")
none(route({ default = DEFAULT, security = '' }, security), "'security' with security = '' is dropped")
only(route({ default = DEFAULT }, security), DEFAULT, "'security' with security missing goes to default")
local function other() Logger.Fatal('oxide-test', 'mdt', 'other') end
only(route({ default = DEFAULT, errors = ERRORS }, other), DEFAULT, 'an unmapped category goes to default, never to errors')

-- Every other path that emits category 'error' reaches the errors webhook.
local hooks = { default = DEFAULT, errors = ERRORS }
only(route(hooks, function()
    Logger.SafeCall(function() error('safecall boom') end, 'oxide-test', 'spawn')
end), ERRORS, 'server SafeCall errors go to errors')
only(route(hooks, function()
    source = 7
    netHandlers['oxide-logger:client:error']({ resource = 'oxide-test', error = 'client boom', traceback = 'tb' })
end), ERRORS, 'client errors forwarded to the server go to errors')
only(route(hooks, function() Logger.Error('oxide-test', 'error', 'plain error') end), ERRORS, "Error with category 'error' goes to errors")
only(route(hooks, function() Logger.Fatal('oxide-test', 'error', 'plain fatal') end), ERRORS, "Fatal with category 'error' goes to errors")
only(route(hooks, function()
    source = 7
    netHandlers['oxide-logger:client:log']({ resource = 'oxide-test', category = 'error', level = 'error', message = 'client log' })
end), ERRORS, "client Error logs with category 'error' go to errors")
none(route(hooks, function() Logger.Info('oxide-test', 'error', 'below MinLevel') end), "Info with category 'error' stays below MinLevel")

realPrint(('discord_routing: %d checks passed'):format(checks))
