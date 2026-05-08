local resourceName = GetCurrentResourceName()

local function readVersion(resource)
    if GetResourceState(resource) == 'missing' then return nil end
    local v = GetResourceMetadata(resource, 'version', 0)
    return v ~= '' and v or nil
end

local INCLUDE = { ['o-link'] = true, ox_lib = true, oxmysql = true, ox_target = true }

local function listOxideResources()
    local out = {}
    local total = GetNumResources()
    for i = 0, total - 1 do
        local name = GetResourceByFindIndex(i)
        if name and (INCLUDE[name] or name:find('^oxide%-')) then
            out[#out + 1] = {
                name    = name,
                version = readVersion(name),
                state   = GetResourceState(name),
            }
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

local function buildSnapshot()
    local caps = olink._getCapabilities and olink._getCapabilities() or {}
    local providers = {}
    for namespace, info in pairs(caps) do
        local ns = rawget(olink, namespace)
        local providerName = nil
        if type(ns) == 'table' and type(ns.GetResourceName) == 'function' then
            local ok, name = pcall(ns.GetResourceName)
            if ok then providerName = name end
        end
        providers[namespace] = {
            kind     = info.kind,
            loaded   = info.loaded,
            provider = providerName,
        }
    end

    local frameworkName = 'unknown'
    if olink.framework and olink.framework.GetName then
        local ok, name = pcall(olink.framework.GetName)
        if ok then frameworkName = name end
    end

    return {
        generated_at = os.date('!%Y-%m-%dT%H:%M:%SZ'),
        host = {
            artifact_version = GetConvar('version', 'unknown'),
            server_name      = GetConvar('sv_projectName', 'unknown'),
            description      = GetConvar('sv_projectDesc', ''),
            game_build       = GetConvar('sv_enforceGameBuild', 'unknown'),
            onesync          = GetConvar('onesync', 'unknown'),
        },
        framework  = frameworkName,
        olink = {
            version    = readVersion('o-link'),
            namespaces = providers,
        },
        versions = {
            ox_lib   = readVersion('ox_lib'),
            oxmysql  = readVersion('oxmysql'),
            ['o-link']      = readVersion('o-link'),
            ['oxide-logger'] = readVersion('oxide-logger'),
        },
        resources      = listOxideResources(),
        recent_errors  = ErrorCapture.GetRecent(Config.Diag.RecentErrors or 50),
    }
end

local function writeSnapshot(snapshot)
    local dir = Config.Diag.SnapshotDir or 'data/diag'
    local path = ('%s/diag-%d.json'):format(dir, os.time())
    local ok, encoded = pcall(json.encode, snapshot)
    if not ok then return nil end
    SaveResourceFile(resourceName, path, encoded, -1)
    return path
end

local function isAuthorized(src)
    if src == 0 then return true end
    if Config.Diag.RequireAce and Config.Diag.RequireAce ~= '' then
        if IsPlayerAceAllowed(tostring(src), Config.Diag.RequireAce) then return true end
    end
    if olink.framework and olink.framework.IsAdmin then
        local ok, isAdmin = pcall(olink.framework.IsAdmin, src)
        if ok and isAdmin then return true end
    end
    return false
end

RegisterCommand('oxide:diag', function(source, _args, _raw)
    if not isAuthorized(source) then
        if source ~= 0 then
            Reply(source, '^1[oxide:diag]^7 Permission denied.')
        end
        return
    end

    local snapshot = buildSnapshot()
    local path = writeSnapshot(snapshot)

    local providersLoaded = 0
    local providersFallback = 0
    for _, info in pairs(snapshot.olink.namespaces) do
        if info.kind == 'real' then providersLoaded = providersLoaded + 1
        elseif info.kind == 'fallback' then providersFallback = providersFallback + 1 end
    end

    local lines = {
        '^2[oxide:diag]^7 Diagnostic snapshot generated:',
        ('  framework      : ^5%s^7'):format(snapshot.framework),
        ('  o-link version : ^5%s^7'):format(snapshot.olink.version or 'unknown'),
        ('  namespaces     : ^2%d real^7 / ^3%d fallback^7'):format(providersLoaded, providersFallback),
        ('  resources      : ^5%d^7 oxide-* / o-link / ox_*'):format(#snapshot.resources),
        ('  recent errors  : ^5%d^7'):format(#snapshot.recent_errors),
        ('  snapshot file  : ^5%s/%s^7'):format(resourceName, path or '(write failed)'),
    }

    for _, line in ipairs(lines) do Reply(source, line) end
end, true)
