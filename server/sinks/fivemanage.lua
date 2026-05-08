FivemanageSink = {}

local minLevel = NormalizeLevel(Config.Fivemanage.MinLevel)

local function resolveApiKey()
    local convar = Config.Fivemanage.ApiKeyConvar
    if type(convar) == 'string' and convar ~= '' then
        local fromConvar = GetConvar(convar, '')
        if fromConvar ~= '' then return fromConvar end
    end
    local inline = Config.Fivemanage.ApiKey
    if type(inline) == 'string' and inline ~= '' then return inline end
    return nil
end

local apiKey = resolveApiKey()
if Config.Fivemanage.Enabled and not apiKey then
    print('^3[oxide-logger]^7 Fivemanage sink enabled but no API key found (convar: '
        .. tostring(Config.Fivemanage.ApiKeyConvar) .. ') — sink disabled')
end

local queue = { entries = {}, scheduled = false, backoffMs = nil }

local function buildEntry(entry)
    local data = entry.data
    if data ~= nil then
        local ok = pcall(json.encode, data)
        if not ok then data = { unencodable = true } end
    end

    local metadata = {
        category = entry.category,
        side     = entry.side,
        source   = entry.source,
        data     = data,
    }

    return {
        level     = (entry.levelName or 'INFO'):lower(),
        message   = entry.message or '',
        resource  = entry.resource or '-',
        timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ', entry.timestamp),
        metadata  = metadata,
    }
end

local function prepend(list)
    if #list == 0 then return end
    local existing = queue.entries
    queue.entries = list
    table.move(existing, 1, #existing, #list + 1, queue.entries)
end

local flush
local function scheduleFlush()
    if queue.scheduled then return end
    queue.scheduled = true
    local delay = queue.backoffMs or Config.Fivemanage.BatchWindowMs or 2000
    SetTimeout(delay, flush)
end

flush = function()
    queue.scheduled = false
    if #queue.entries == 0 then return end

    local maxBatch = Config.Fivemanage.MaxBatchSize or 50
    local sending, remaining = {}, {}
    for i, e in ipairs(queue.entries) do
        if i <= maxBatch then sending[#sending + 1] = e
        else remaining[#remaining + 1] = e end
    end
    queue.entries = {}

    local body = json.encode(sending)
    local headers = {
        ['Content-Type']  = 'application/json',
        ['Authorization'] = apiKey,
    }

    PerformHttpRequest(Config.Fivemanage.Endpoint, function(status, respBody, _)
        if status == 429 then
            local backoff = (queue.backoffMs and queue.backoffMs * 2)
                or (Config.Fivemanage.BackoffStartMs or 2000)
            local maxBackoff = Config.Fivemanage.MaxBackoffMs or 60000
            if backoff > maxBackoff then backoff = maxBackoff end
            queue.backoffMs = backoff
            prepend(sending)
        elseif status >= 200 and status < 300 then
            queue.backoffMs = nil
            prepend(remaining)
        else
            -- Drop the batch on permanent failure (4xx/5xx) so we don't loop.
            queue.backoffMs = nil
            prepend(remaining)
            print(('^3[oxide-logger]^7 fivemanage returned status %d: %s')
                :format(status, tostring(respBody):sub(1, 200)))
        end

        if #queue.entries > 0 then scheduleFlush() end
    end, 'POST', body, headers)
end

function FivemanageSink.Emit(entry)
    if not Config.Fivemanage.Enabled then return end
    if not apiKey then return end
    if entry.level < minLevel then return end

    queue.entries[#queue.entries + 1] = buildEntry(entry)
    scheduleFlush()
end
