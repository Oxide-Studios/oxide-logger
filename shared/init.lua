-- Guarded: this is a shared_script, so an unguarded bridge call here takes the
-- whole resource down on both sides when o-link is missing or errored -- and
-- every consumer's exports['oxide-logger']:Info(...) call with it. Falling back
-- to an empty table keeps the `olink.x and olink.x.y` guards downstream working
-- instead of nil-indexing.
local function resolveOlink()
    if GetResourceState('o-link') == 'missing' then return nil end
    local ok, bridge = pcall(function() return exports['o-link']:olink() end)
    if ok and type(bridge) == 'table' then return bridge end
    return nil
end

olink = resolveOlink()
if not olink then
    print('^3[oxide-logger]^7 o-link unavailable -- logging still works, but admin checks are disabled.^0')
    olink = {}
end

Levels = {
    trace = 1,
    debug = 2,
    info  = 3,
    warn  = 4,
    error = 5,
    fatal = 6,
}

LevelNames = { 'TRACE', 'DEBUG', 'INFO', 'WARN', 'ERROR', 'FATAL' }

function NormalizeLevel(level)
    if type(level) == 'number' then
        return level >= 1 and level <= 6 and level or Levels.info
    end
    if type(level) == 'string' then
        return Levels[level:lower()] or Levels.info
    end
    return Levels.info
end

function ParseLevel(level)
    if type(level) == 'number' and level >= 1 and level <= 6 then return level end
    if type(level) == 'string' then return Levels[level:lower()] end
    return nil
end

function EncodeTruncated(data, maxLen)
    if data == nil then return nil end
    local ok, encoded = pcall(json.encode, data)
    if not ok or type(encoded) ~= 'string' then return '<unencodable>' end
    if maxLen and #encoded > maxLen then
        return encoded:sub(1, maxLen) .. '...'
    end
    return encoded
end

-- Functions passed through an export arrive as funcref tables called through __call.
function IsCallable(value)
    if type(value) == 'function' then return true end
    if type(value) ~= 'table' then return false end
    local mt = getmetatable(value)
    return type(mt) == 'table' and mt.__call ~= nil
end

-- The resource a SafeCall error names: its resource argument, else the resource that called
-- SafeCall. Call it when SafeCall starts, not inside the error handler.
function SafeCallResource(resource)
    if type(resource) == 'string' and resource ~= '' then return resource end
    return GetInvokingResource() or 'unknown'
end

-- A function from another resource that fails reaches SafeCall's handler as nil, because FiveM
-- prints its error in that resource's console and passes nothing back.
function SafeCallMessage(err, resource)
    if err ~= nil then return tostring(err) end
    return ("A function passed to SafeCall from %s failed. Its error is in that resource's own console (F8 on the client).")
        :format(resource)
end

-- FiveM client Lua has no os library; GetCloudTimeAsInt is unix seconds there too.
local function unixTime()
    if os then return os.time() end
    return GetCloudTimeAsInt()
end

function MakeErrorRing(opts)
    local size = (opts and opts.size) or 100
    local ring = {}
    local index = 1
    local seq = 0

    local api = {}

    function api.Push(entry)
        seq = seq + 1
        entry.seq = seq
        entry.timestamp = entry.timestamp or unixTime()
        ring[index] = entry
        index = (index % size) + 1
    end

    function api.GetAll()
        local out = {}
        local start = index
        for i = 0, size - 1 do
            local pos = ((start - 1 + i) % size) + 1
            local e = ring[pos]
            if e then out[#out + 1] = e end
        end
        return out
    end

    function api.GetRecent(limit)
        limit = limit or 50
        local out = {}
        local count = 0
        local pos = index - 1
        if pos < 1 then pos = size end
        for _ = 1, size do
            local e = ring[pos]
            if not e then break end
            count = count + 1
            out[count] = e
            if count >= limit then break end
            pos = pos - 1
            if pos < 1 then pos = size end
        end
        local reversed = {}
        for i = count, 1, -1 do
            reversed[#reversed + 1] = out[i]
        end
        return reversed
    end

    function api.Clear()
        ring = {}
        index = 1
        seq = 0
    end

    return api
end
