FileSink = {}

local resourceName = GetCurrentResourceName()
local resourcePath = GetResourcePath(resourceName)
local buffers = {}
local flushScheduled = false
local createdDirs = {}
local minLevel = NormalizeLevel(Config.File.MinLevel)

local function relativePath(resource)
    return ('logs/%s-%s.log'):format(resource, os.date('%Y-%m-%d'))
end

local function absolutePath(rel)
    return resourcePath .. '/' .. rel
end

-- `logs/` ships as `logs/.gitkeep` since SaveResourceFile does not auto-create
-- parent dirs. Touch the daily file via SaveResourceFile so io.open append has
-- a target.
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
