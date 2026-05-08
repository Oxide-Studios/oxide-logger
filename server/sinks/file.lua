FileSink = {}

local resourceName = GetCurrentResourceName()
local resourcePath = GetResourcePath(resourceName)
local buffers = {}
local flushScheduled = false
local createdDirs = {}
local minLevel = NormalizeLevel(Config.File.MinLevel)

local function todayFolder()
    return os.date('%Y-%m-%d')
end

local function relativePath(resource)
    return ('data/logs/%s/%s.log'):format(todayFolder(), resource)
end

local function absolutePath(rel)
    return resourcePath .. '/' .. rel
end

-- SaveResourceFile is the only API that creates intermediate directories,
-- so we touch the file once with empty content before switching to io.open
-- in append mode for actual writes (avoids rewriting the whole file).
local function ensureDir(rel)
    if createdDirs[rel] then return end
    if not LoadResourceFile(resourceName, rel) then
        SaveResourceFile(resourceName, rel, '', -1)
    end
    createdDirs[rel] = true
end

local function appendBuffer(path, line)
    local buf = buffers[path]
    if not buf then
        buf = {}
        buffers[path] = buf
    end
    buf[#buf + 1] = line
end

local function flushNow()
    flushScheduled = false
    for rel, buf in pairs(buffers) do
        if #buf > 0 then
            ensureDir(rel)
            local f = io.open(absolutePath(rel), 'a')
            if f then
                f:write(table.concat(buf, '\n'), '\n')
                f:close()
            end
            buffers[rel] = nil
        end
    end
end

local function scheduleFlush()
    if flushScheduled then return end
    flushScheduled = true
    SetTimeout(Config.File.FlushIntervalMs or 1000, flushNow)
end

function FileSink.Emit(entry)
    if not Config.File.Enabled then return end
    if entry.level < minLevel then return end

    local encoded = EncodeTruncated({
        ts       = entry.timestamp,
        level    = entry.levelName,
        resource = entry.resource,
        category = entry.category,
        message  = entry.message,
        data     = entry.data,
        side     = entry.side,
        source   = entry.source,
    })
    if not encoded or encoded == '<unencodable>' then return end

    appendBuffer(relativePath(entry.resource), encoded)
    scheduleFlush()
end

function FileSink.Flush()
    flushNow()
end

AddEventHandler('onResourceStop', function(stopped)
    if stopped == resourceName then
        flushNow()
    end
end)
