# oxide-logger

Free, opt-in logging suite for the [Oxide Framework](https://github.com/WHEREISDAN). Provides the `o-link` `logger` namespace with console, rotating file, and Discord webhook sinks, plus the `/oxide:diag` snapshot command and `SafeCall` error capture.

It is fully optional — every other Oxide resource calls logging through `olink.logger`, and `o-link` ships a no-op `_default` so servers can run without `oxide-logger` installed.

## Features

- **Six log levels** — `trace` < `debug` < `info` < `warn` < `error` < `fatal`
- **Three sinks** — colored console, rotating-by-day file, Discord webhooks (per-category routing, batching, rate-limit aware)
- **Per-resource level overrides** — set defaults in config, change live with `/oxlog level <resource> <level>`
- **Error ring buffer** — last N errors retained server-side and client-side for forensic snapshots
- **`SafeCall` wrapper** — `xpcall`-style execution that auto-captures errors with traceback
- **`/oxide:diag` command** — generates a JSON snapshot with framework, o-link namespaces, resource versions, and recent errors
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
| File | `Enabled`, `MinLevel`, `FlushIntervalMs` | Daily rotation under `data/logs/YYYY-MM-DD/<resource>.log`. |
| Discord | `Enabled`, `MinLevel`, `Username`, `AvatarUrl` | Embed identity. Default `MinLevel` is `warn` to avoid burning rate limits. |
| Discord | `Webhooks` | Per-category routing (`default`, `errors`, `security`, `transactions`, …). Empty string disables. |
| Discord | `BatchWindowMs`, `BackoffStartMs`, `MaxBackoffMs` | Batching window and 429 backoff (doubles up to max). |
| ErrorCapture | `BufferSize`, `LogOnCapture` | Ring size; whether captured errors auto-emit a `fatal` log. |
| Diag | `RequireAce`, `RecentErrors`, `SnapshotDir` | Ace permission gate, errors-in-snapshot count, output dir. |

## Usage (via `o-link`)

All consumers should go through `o-link` so the resource remains drop-in optional:

```lua
olink = exports['o-link']:olink()

olink.logger.Info('oxide-banking', 'transaction', 'Player deposited', { src = source, amount = 1000 })
olink.logger.Warn('oxide-shops', 'inventory', 'Stock low', { item = 'bread', remaining = 2 })
olink.logger.Error('oxide-police', 'mdt', 'Failed to load case', { caseId = id, err = err })

-- Wraps fn in xpcall and auto-captures the traceback on error
local result = olink.logger.SafeCall(function()
    return doSomethingRisky()
end, 'oxide-vehicles', 'spawn')
```

### API surface (server + client)

| Function | Description |
|---|---|
| `Trace/Debug/Info/Warn/Error/Fatal(resource, category, message, data?)` | Emit a log entry at that level. |
| `Event(resource, category, eventName, data?)` | Alias of `Info` for high-signal audit events. |
| `CaptureError(resource, errorMessage, traceback?, source?)` | Push to ring buffer; emits a `fatal` log if `LogOnCapture`. |
| `SafeCall(fn, resource, category?)` | Run `fn` in `xpcall`, auto-capture on error. Returns `fn`'s result or `nil`. |
| `SetLevel(resource, level)` | Live override for a resource's threshold. |
| `GetLevel(resource)` | Returns the active level name (`'info'`, `'debug'`, …). |

`category` is a free-form string used for Discord webhook routing and grep-friendly filtering (e.g. `'transactions'`, `'security'`, `'mdt'`).

## Commands

### `/oxlog`

Server console or admin (gated via `olink.framework.IsAdmin`).

```
/oxlog level <resource> <trace|debug|info|warn|error|fatal>
/oxlog flush
```

### `/oxide:diag`

Generates a JSON snapshot in `data/diag/diag-<epoch>.json` and prints a summary. Authorization order:

1. Server console (`source == 0`) — always allowed.
2. `IsPlayerAceAllowed(src, Config.Diag.RequireAce)` — default ace `command.oxide:diag`.
3. `olink.framework.IsAdmin(src)` fallback.

Snapshot contents: artifact version, server name, game build, OneSync mode, detected framework, `o-link` version, every namespace's provider + kind (`real` / `fallback`), all installed `oxide-*` / `o-link` / `ox_*` resources with state and version, and the most recent N errors from the ring buffer.

## Sinks

### Console
Colored single-line output: `[HH:MM:SS] [resource][LEVEL] category: message {data}`. Disable `IncludeData` for cleaner consoles.

### File
- Path: `<resource>/data/logs/YYYY-MM-DD/<source-resource>.log`
- One JSON object per line (`{ ts, level, resource, category, message, data, side, source }`)
- Buffered and flushed every `FlushIntervalMs` (default 1s); flushed on resource stop or via `/oxlog flush`.

### Discord
- Routes by `category` — uses `Webhooks[category]` then falls back to `Webhooks.default`. If neither is set, the entry is dropped.
- Batches up to 10 embeds per webhook per `BatchWindowMs`.
- On HTTP 429, doubles backoff (capped at `MaxBackoffMs`) and re-queues. Other non-2xx statuses are reported once to console.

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
