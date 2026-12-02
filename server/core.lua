Logger = {}

local resourceLevels = {}
local defaultLevel = NormalizeLevel(Config.DefaultLevel)

for resource, level in pairs(Config.Levels or {}) do
    resourceLevels[resource] = NormalizeLevel(level)
end

local function thresholdFor(resource)
    return resourceLevels[resource] or defaultLevel
end

local function dispatch(resource, category, level, message, data, origin)
    if not Config.Enabled then return false end
    if type(resource) ~= 'string' or resource == '' then return false end
    if level < thresholdFor(resource) then return false end

    local entry = {
        timestamp = os.time(),
        resource  = resource,
        category  = type(category) == 'string' and category or '-',
        level     = level,
        levelName = LevelNames[level] or 'INFO',
        message   = type(message) == 'string' and message or tostring(message or ''),
        data      = data,
        side      = origin and origin.side or 'server',
        source    = origin and origin.source or nil,
    }

    ConsoleSink.Emit(entry)
    FileSink.Emit(entry)
    DiscordSink.Emit(entry)
    FivemanageSink.Emit(entry)
    return true
end

local function makeLeveled(level)
    return function(resource, category, message, data)
        return dispatch(resource, category, level, message, data)
    end
end

for name, lvl in pairs(Levels) do
    Logger[name:sub(1, 1):upper() .. name:sub(2)] = makeLeveled(lvl)
end

Logger.Event = Logger.Info

function Logger.CaptureError(resource, errorMessage, traceback, source)
    if not Config.Enabled then return end
    ErrorCapture.Push({
        resource  = resource,
        error     = errorMessage,
        traceback = traceback,
        source    = source,
    })
    if Config.ErrorCapture.LogOnCapture then
        dispatch(resource, 'error', Levels.fatal, errorMessage, {
            traceback = traceback,
        }, { side = 'server', source = source })
    end
end

function Logger.SafeCall(fn, resource, category)
    if not IsCallable(fn) then return nil end
    local caller = SafeCallResource(resource)
    local function handler(err)
        local tb = debug.traceback(tostring(err), 2)
        Logger.CaptureError(resource or 'unknown', SafeCallMessage(err, caller), tb)
        return tb
    end
    local ok, result = xpcall(fn, handler)
    if ok then return result end
    return nil
end

function Logger.SetLevel(resource, level)
    if type(resource) ~= 'string' or resource == '' then return false end
    local parsed = ParseLevel(level)
    if not parsed then return false end
    resourceLevels[resource] = parsed
    return true
end

function Logger.GetLevel(resource)
    local lvl = resourceLevels[resource] or defaultLevel
    return (LevelNames[lvl] or 'INFO'):lower()
end

function Logger.DispatchClient(resource, category, level, message, data, source)
    return dispatch(resource, category, level, message, data, { side = 'client', source = source })
end
