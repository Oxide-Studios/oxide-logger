local INTERNAL = { DispatchClient = true }

for name, fn in pairs(Logger) do
    if type(fn) == 'function' and not INTERNAL[name] then exports(name, fn) end
end

exports('GetRecentErrors', function(limit) return ErrorCapture.GetRecent(limit or 50) end)
exports('FlushFileSink', function() FileSink.Flush() end)

RegisterCommand('oxlog', function(source, args)
    if source ~= 0 then
        if not (olink.framework and olink.framework.IsAdmin) then return end
        local ok, isAdmin = pcall(olink.framework.IsAdmin, source)
        if not (ok and isAdmin) then return end
    end

    local sub = args[1]
    if sub == 'level' and args[2] and args[3] then
        local resource, level = args[2], args[3]
        local ok = Logger.SetLevel(resource, level)
        Reply(source, ok
            and ('^2[oxide-logger]^7 level for "%s" set to %s'):format(resource, level)
            or  ('^1[oxide-logger]^7 invalid level "%s"'):format(level))
    elseif sub == 'flush' then
        FileSink.Flush()
        Reply(source, '^2[oxide-logger]^7 file sink flushed')
    else
        Reply(source, '^3[oxide-logger]^7 usage: /oxlog level <resource> <trace|debug|info|warn|error|fatal>  |  /oxlog flush')
    end
end, false)

print('^2[oxide-logger]^7 ready — sinks: console=' .. tostring(Config.Console.Enabled)
    .. ', file=' .. tostring(Config.File.Enabled)
    .. ', discord=' .. tostring(Config.Discord.Enabled)
    .. ', fivemanage=' .. tostring(Config.Fivemanage.Enabled))
