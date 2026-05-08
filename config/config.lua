Config = {}

-- Master switch. When false, every sink is bypassed and calls become no-ops.
Config.Enabled = true

-- Default minimum level applied to any resource without an explicit override.
-- Levels: 'trace' < 'debug' < 'info' < 'warn' < 'error' < 'fatal'
Config.DefaultLevel = 'info'

-- Per-resource level overrides. Use '/oxlog level <resource> <level>' at
-- runtime to change without restart.
Config.Levels = {
    -- ['oxide-banking'] = 'debug',
}

Config.Console = {
    Enabled = true,
    -- Show the data table inline (pretty-printed). Disable for cleaner consoles.
    IncludeData = true,
    -- When data tables exceed this serialized length, summarize instead.
    MaxDataLength = 400,
}

Config.File = {
    Enabled = true,
    -- Levels written to file. Anything below the resource level is filtered first.
    MinLevel = 'debug',
    FlushIntervalMs = 1000,
}

-- Set webhook URLs per category. The 'default' webhook receives anything not
-- explicitly mapped. Leave a value as '' or nil to disable that category.
Config.Discord = {
    Enabled = false,
    -- Keep this >= warn in production to avoid burning rate limits on Info noise.
    MinLevel = 'warn',
    Username = 'Oxide Logger',
    AvatarUrl = '',
    -- Per-category routing. Categories are the second arg to log calls.
    Webhooks = {
        default      = '',
        errors       = '',
        security     = '',
        transactions = '',
    },
    -- Discord caps at ~5 requests / 2s per webhook.
    BatchWindowMs = 2000,
    -- Initial backoff after a 429 response (doubles up to MaxBackoffMs).
    BackoffStartMs = 2000,
    MaxBackoffMs = 60000,
}

Config.Fivemanage = {
    Enabled = false,
    -- Lower threshold than Discord since Fivemanage's dashboard scales further.
    -- Keep Info+ in production for normal observability; bump to Warn for cost control.
    MinLevel = 'warn',
    -- Convar name read from server.cfg. Empty/missing convar disables the sink.
    -- The legacy media key (FIVEMANAGE_MEDIA_API_KEY) is owned by oxide-police —
    -- do NOT reuse it here; create a separate logs token in the FM dashboard.
    ApiKeyConvar = 'FIVEMANAGE_API_KEY',
    -- Inline fallback (less secure — prefer the convar).
    ApiKey = '',
    Endpoint = 'https://api.fivemanage.com/api/v3/logs',
    -- Batch window so a burst of logs gets coalesced into one HTTP request.
    BatchWindowMs = 2000,
    -- Hard cap on entries per request (FM limit unspecified; clamp ourselves).
    MaxBatchSize = 50,
    -- 429 / network-error backoff (doubles up to MaxBackoffMs).
    BackoffStartMs = 2000,
    MaxBackoffMs = 60000,
}

Config.ErrorCapture = {
    -- Ring buffer size for /oxide:diag.
    BufferSize = 100,
    -- Auto-log Fatal on captured errors. Disable if you want SafeCall to be silent.
    LogOnCapture = true,
}

Config.Diag = {
    -- ace permission required (in addition to the o-link IsAdmin check).
    RequireAce = 'command.oxide:diag',
    RecentErrors = 50,
    -- Single-level dir. FiveM's SaveResourceFile only auto-creates ONE parent
    -- dir (verified vs core_cinematics' projects/ pattern), so multi-level
    -- paths like 'data/diag' silently fail.
    SnapshotDir = 'diag',
}
