fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'oxide-logger'
author 'Oxide Studios'
description "Free, opt-in logging suite for the Oxide Framework. Provides the o-link logger namespace with console, rotating file, Discord webhook and Fivemanage sinks, SafeCall error capture, and the captured-error history that enriches o-link's /oxide:diag snapshot."
version '1.1.1'

escrow_ignore {
    'config/*.lua',
}

shared_scripts {
    '@ox_lib/init.lua',
    'config/config.lua',
    'shared/init.lua',
}

server_scripts {
    'server/util.lua',
    'server/sinks/console.lua',
    'server/sinks/file.lua',
    'server/sinks/discord.lua',
    'server/sinks/fivemanage.lua',
    'server/error_capture.lua',
    'server/core.lua',
    'server/netevents.lua',
    'server/diag.lua',
    'server/main.lua',
}

client_scripts {
    'client/error_capture.lua',
    'client/core.lua',
    'client/main.lua',
}

dependencies {
    'ox_lib',
    'o-link',
}
