DiscordSink = {}

local LEVEL_COLOR = {
    [Levels.trace] = 0x707070,
    [Levels.debug] = 0xA0A0A0,
    [Levels.info]  = 0x3BA55D,
    [Levels.warn]  = 0xE5A642,
    [Levels.error] = 0xED4245,
    [Levels.fatal] = 0x8B0000,
}

local minLevel = NormalizeLevel(Config.Discord.MinLevel)
local queues = {}

local function nonEmpty(url)
    if type(url) ~= 'string' or url == '' then return nil end
    return url
end

local function resolveWebhook(category)
    local webhooks = Config.Discord.Webhooks or {}
    local url = webhooks[category]
    -- Captured errors log under category 'error', but the config names their webhook 'errors'.
    if not url and category == 'error' then url = nonEmpty(webhooks.errors) end
    return nonEmpty(url or webhooks.default)
end

local function buildEmbed(entry)
    local fields = {
        { name = 'Resource', value = entry.resource or '-', inline = true },
        { name = 'Category', value = entry.category or '-', inline = true },
        { name = 'Level',    value = entry.levelName,       inline = true },
    }

    if entry.source then
        fields[#fields + 1] = { name = 'Source', value = tostring(entry.source), inline = true }
    end

    if entry.data then
        local encoded = EncodeTruncated(entry.data, 1000)
        if encoded and encoded ~= '<unencodable>' then
            fields[#fields + 1] = { name = 'Data', value = '```json\n' .. encoded .. '\n```', inline = false }
        end
    end

    return {
        title = ('[%s] %s'):format(entry.resource or '-', entry.levelName),
        description = entry.message or '',
        color = LEVEL_COLOR[entry.level] or 0x808080,
        timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ', entry.timestamp),
        fields = fields,
    }
end

local function prepend(q, list)
    if #list == 0 then return end
    local existing = q.entries
    q.entries = list
    table.move(existing, 1, #existing, #list + 1, q.entries)
end

local flushQueue
local function scheduleFlush(url)
    local q = queues[url]
    if not q or q.scheduled then return end
    q.scheduled = true
    local delay = q.backoffMs or Config.Discord.BatchWindowMs or 2000
    SetTimeout(delay, function() flushQueue(url) end)
end

flushQueue = function(url)
    local q = queues[url]
    if not q then return end
    q.scheduled = false

    local entries = q.entries
    if #entries == 0 then return end
    q.entries = {}

    local embeds = {}
    local remaining = {}
    for i, entry in ipairs(entries) do
        if i <= 10 then
            embeds[#embeds + 1] = buildEmbed(entry)
        else
            remaining[#remaining + 1] = entry
        end
    end

    local payload = {
        username = Config.Discord.Username or 'Oxide Logger',
        avatar_url = (Config.Discord.AvatarUrl ~= '' and Config.Discord.AvatarUrl) or nil,
        embeds = embeds,
    }

    PerformHttpRequest(url, function(status, _, _)
        if status == 429 then
            local backoff = (q.backoffMs and q.backoffMs * 2) or (Config.Discord.BackoffStartMs or 2000)
            local maxBackoff = Config.Discord.MaxBackoffMs or 60000
            if backoff > maxBackoff then backoff = maxBackoff end
            q.backoffMs = backoff
            prepend(q, entries)
        else
            q.backoffMs = nil
            prepend(q, remaining)
            if status < 200 or status >= 300 then
                print(('^3[oxide-logger]^7 Discord webhook returned status %d'):format(status))
            end
        end

        if #q.entries > 0 then scheduleFlush(url) end
    end, 'POST', json.encode(payload), { ['Content-Type'] = 'application/json' })
end

function DiscordSink.Emit(entry)
    if not Config.Discord.Enabled then return end
    if entry.level < minLevel then return end

    local url = resolveWebhook(entry.category)
    if not url then return end

    local q = queues[url]
    if not q then
        q = { entries = {}, scheduled = false, backoffMs = nil }
        queues[url] = q
    end

    q.entries[#q.entries + 1] = entry
    scheduleFlush(url)
end
