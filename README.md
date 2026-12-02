# oxide-logger

Free, opt-in logging suite for the [Oxide Framework](https://github.com/Oxide-Studios). Provides the `o-link` `logger` namespace with console, rotating file, Discord webhook and Fivemanage sinks, `SafeCall` error capture, and the captured-error history that enriches `o-link`'s `/oxide:diag` snapshot.

It is fully optional. Every other Oxide resource logs through `olink.logger`; without `oxide-logger`, `o-link` sends those logs to the console through `ox_lib` (and to `lib.logger` when the `ox:logger` convar is set), so servers run fine without it.

## Features

- **Six log levels** — `trace` < `debug` < `info` < `warn` < `error` < `fatal`
- **Four sinks** — colored console, rotating-by-day file, Discord webhooks (per-category routing, batching, rate-limit aware) and Fivemanage
- **Per-resource level overrides** — set defaults in config, change live with `/oxlog level <resource> <level>`
- **Error ring buffer** — the last `BufferSize` captured errors, from the server and from players' clients, kept on the server for `/oxide:diag` snapshots
- **`SafeCall` wrapper** — `xpcall`-style execution that auto-captures errors with traceback
- **Error history for `/oxide:diag`** — o-link's diagnostic snapshot includes this resource's captured errors whenever it is running
- **Client → server forwarding** — client logs and errors are funneled to the same sinks as server logs

## Dependencies

```lua
dependencies {
    'ox_lib',
    'o-link',
}
```

`oxide-logger` must load **after** `o-link` and **before** any resource that calls `olink.logger.*`.

## Configuration

All settings live in [`config/config.lua`](./config/config.lua). The file is in `escrow_ignore` — edit freely.

| Section | Key | Description |
|---|---|---|
| Root | `Config.Enabled` | Master kill-switch. When `false` every sink is bypassed. |
| Root | `Config.DefaultLevel` | Minimum level for any resource without an override. |
| Root | `Config.Levels` | Per-resource overrides, e.g. `['oxide-banking'] = 'debug'`. |
| Console | `Enabled`, `IncludeData`, `MaxDataLength` | Toggle, inline-data toggle, and truncation length. |
| File | `Enabled`, `MinLevel`, `FlushIntervalMs` | Daily rotation under `logs/<resource>-YYYY-MM-DD.log`. |
| Discord | `Enabled`, `MinLevel`, `Username`, `AvatarUrl` | Embed identity. Default `MinLevel` is `warn` to avoid burning rate limits. |
| Discord | `Webhooks` | Per-category routing (`default`, `errors`, `security`, `transactions`, …). A category with no key goes to `default`; an empty string turns that category off. `errors` receives captured errors (category `'error'`), falling back to `default` when empty. See [Discord](#discord). |
| Discord | `BatchWindowMs`, `BackoffStartMs`, `MaxBackoffMs` | Batching window and 429 backoff (doubles up to max). |
| ErrorCapture | `BufferSize`, `LogOnCapture` | Ring size; whether captured errors auto-emit a `fatal` log with category `'error'`. |
| Fivemanage | `Enabled`, `MinLevel`, `ApiKeyConvar`, `ApiKey`, `Endpoint` | Off by default. The API key is read from the `ApiKeyConvar` convar (`FIVEMANAGE_API_KEY`), then from `ApiKey`. Default `MinLevel` is `warn`. |
| Fivemanage | `BatchWindowMs`, `MaxBatchSize`, `BackoffStartMs`, `MaxBackoffMs` | Batching window, entries per request, and 429 backoff (doubles up to max). |

## Usage (via `o-link`)

All consumers should go through `o-link` so the resource remains drop-in optional:

```lua
olink = exports['o-link']:olink()

olink.logger.Info('oxide-banking', 'transaction', 'Player deposited', { src = source, amount = 1000 })
olink.logger.Warn('oxide-shops', 'inventory', 'Stock low', { item = 'bread', remaining = 2 })
olink.logger.Error('oxide-police', 'mdt', 'Failed to load case', { caseId = id, err = err })

-- Wraps fn in xpcall and auto-captures the traceback on error (o-link 1.15.0 or newer;
-- an older o-link returns nil without running a function from another resource)
local result = olink.logger.SafeCall(function()
    return doSomethingRisky()
end, 'oxide-vehicles', 'spawn')
```

### API surface

| Function | Description |
|---|---|
| `Trace/Debug/Info/Warn/Error/Fatal(resource, category, message, data?)` | Emit a log entry at that level. |
| `Event(resource, category, eventName, data?)` | Alias of `Info` for high-signal audit events. |
| `CaptureError(resource, errorMessage, traceback?, source?)` | Push to ring buffer; emits a `fatal` log with category `'error'` if `LogOnCapture`. |
| `SafeCall(fn, resource, category?)` | Run `fn` in `xpcall`, auto-capture on error through `CaptureError`, so the error logs with category `'error'` whatever `category` is passed. Returns `fn`'s result or `nil`. `fn` can be a function from another resource; when such a function fails, its error prints in that resource's own console and the captured error names the resource (the `resource` argument, else the resource that called `SafeCall`). |
| `SetLevel(resource, level)` | Server only. Live override for a resource's threshold. |
| `GetLevel(resource)` | Server only. Returns the active level name (`'info'`, `'debug'`, …). |

`category` is a free-form string used for Discord webhook routing and grep-friendly filtering (e.g. `'transactions'`, `'security'`, `'mdt'`).

## Commands

### `/oxlog`

Server console or admin (gated via `olink.framework.IsAdmin`).

```
/oxlog level <resource> <trace|debug|info|warn|error|fatal>
/oxlog flush
```

### `/oxide:diag`

This command now lives in `o-link`, so every server can produce a diagnostic without installing this resource. Run it from the server console or as an admin, then attach the file it writes to `o-link/diag/` to your support ticket. See the `o-link` documentation for the full snapshot contents.

When oxide-logger is installed and running, the snapshot also carries its most recent captured errors (oxide-logger keeps `Config.ErrorCapture.BufferSize`; o-link's `Config.Diag.RecentErrors`, default 50, sets how many go in). Without it, that part of the snapshot reads `null`.

## Sinks

### Console
Colored single-line output: `[HH:MM:SS] [resource][LEVEL] category: message {data}`. Disable `IncludeData` for cleaner consoles.

### File
- Path: `<resource>/logs/<source-resource>-YYYY-MM-DD.log`
- One JSON object per line (`{ ts, level, resource, category, message, data, side, source }`)
- Buffered and flushed every `FlushIntervalMs` (default 1s); flushed on resource stop or via `/oxlog flush`.

### Discord
- Routes by `category`: uses `Webhooks[category]` when that key exists, otherwise `Webhooks.default`. A key set to `''` turns its category off, with no fallback to `default`. If neither is set, the entry is dropped.
- Captured errors (`SafeCall`, `CaptureError`, and client errors forwarded to the server) log with category `'error'` while `ErrorCapture.LogOnCapture` is on (the default), as does any log call that passes `'error'`. They go to `Webhooks.errors` when it holds a URL, and to `Webhooks.default` when `errors` is `''` or missing. A `Webhooks.error` key, if you add one, takes precedence over `errors`. A log call with category `'errors'` routes by the `errors` key like any other category.
- Batches up to 10 embeds per webhook per `BatchWindowMs`.
- On HTTP 429, doubles backoff (capped at `MaxBackoffMs`) and re-queues. A batch that fails with any other non-2xx status is dropped and reported to console.

### Fivemanage
- Sends entries to the Fivemanage logs API in batches of up to `MaxBatchSize` per `BatchWindowMs`. Each entry carries its category, side, source and data.
- Stays off when enabled without an API key, and says so in the console at start.
- On HTTP 429, doubles backoff (capped at `MaxBackoffMs`) and re-queues. A batch that fails with any other non-2xx status is dropped and reported to console.

## Direct Exports (advanced)

Calling `oxide-logger` exports directly is supported but **not recommended** — prefer `olink.logger.*` so resources remain framework-agnostic. The full server export list mirrors the `Logger` table (`Trace`, `Debug`, `Info`, `Warn`, `Error`, `Fatal`, `Event`, `CaptureError`, `SafeCall`, `SetLevel`, `GetLevel`) plus:

- `GetRecentErrors(limit?)` — recent ring entries, oldest-first.
- `FlushFileSink()` — force a synchronous flush of buffered file writes.

## Load Order

```cfg
ensure ox_lib
ensure oxmysql
ensure o-link
ensure oxide-logger

# everything that uses olink.logger.* loads after this
ensure oxide-core
ensure oxide-banking
# ...
```

## Updating

oxide-logger does not update itself, and o-link's updater only updates o-link. Download the new release from https://github.com/Oxide-Studios/oxide-logger and replace your `oxide-logger` folder with it. Keep your `config/config.lua` and, if you want your old log files, the `logs/` folder. Restart the server.
