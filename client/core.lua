Logger = {}

local function send(level, resource, category, message, data)
    if not Config.Enabled then return false end
    if type(resource) ~= 'string' or resource == '' then return false end
    TriggerServerEvent('oxide-logger:client:log', {
        resource = resource,
        category = category,
        level    = level,
        message  = type(message) == 'string' and message or tostring(message or ''),
        data     = data,
    })
    return true
end

local function leveled(level)
    return function(resource, category, message, data)
        return send(level, resource, category, message, data)
    end
end

for name in pairs(Levels) do
    Logger[name:sub(1, 1):upper() .. name:sub(2)] = leveled(name)
end

Logger.Event = Logger.Info

function Logger.CaptureError(resource, errorMessage, traceback)
    if not Config.Enabled then return end
    ClientErrorCapture.Push({
        resource  = resource,
        error     = errorMessage,
        traceback = traceback,
    })
    TriggerServerEvent('oxide-logger:client:error', {
        resource  = resource,
        error     = errorMessage,
        traceback = traceback,
    })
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
