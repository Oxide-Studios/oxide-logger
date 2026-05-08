ConsoleSink = {}

local LEVEL_COLOR = {
    [Levels.trace] = '^9',
    [Levels.debug] = '^7',
    [Levels.info]  = '^2',
    [Levels.warn]  = '^3',
    [Levels.error] = '^1',
    [Levels.fatal] = '^1',
}

local function formatTimestamp(epoch)
    return os.date('%H:%M:%S', epoch)
end

function ConsoleSink.Emit(entry)
    if not Config.Console.Enabled then return end

    local color = LEVEL_COLOR[entry.level] or '^7'
    local line = ('[%s] %s[%s][%s]^7 %s: %s'):format(
        formatTimestamp(entry.timestamp),
        color,
        entry.resource,
        entry.levelName,
        entry.category or '-',
        entry.message or ''
    )

    if Config.Console.IncludeData and entry.data then
        local serialized = EncodeTruncated(entry.data, Config.Console.MaxDataLength)
        if serialized then
            line = line .. ' ' .. serialized
        end
    end

    print(line)
end
