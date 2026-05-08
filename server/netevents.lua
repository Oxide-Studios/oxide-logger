RegisterNetEvent('oxide-logger:client:log', function(payload)
    local src = source
    if type(payload) ~= 'table' then return end

    local level = NormalizeLevel(payload.level)
    Logger.DispatchClient(
        payload.resource or 'unknown',
        payload.category or '-',
        level,
        payload.message or '',
        payload.data,
        src
    )
end)

RegisterNetEvent('oxide-logger:client:error', function(payload)
    local src = source
    if type(payload) ~= 'table' then return end
    Logger.CaptureError(
        payload.resource or 'unknown',
        tostring(payload.error or ''),
        payload.traceback,
        src
    )
end)
