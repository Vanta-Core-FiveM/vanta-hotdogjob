fx_version 'cerulean'
game 'gta5'
lua54 'yes'
name 'vanta-hotdogjob'
author 'Vanta Core (based on qb-hotdogjob by Kakarot)'
description 'Hot dog stand job for Vanta Core: the stand, the stock, the prices and the sales are all decided by the server'
version '2.0.0'
repository 'https://github.com/Vanta-Core-FiveM/vanta-hotdogjob'

-- Resources that depend on qb-hotdogjob keep working.
provide 'qb-hotdogjob'

shared_scripts {
    '@vanta-core/shared/locale.lua',
    'locales/en.lua',
    'locales/*.lua',
    'config.lua',
}

-- No PolyZone, qb-minigames, progressbar or jQuery needed: lib/ has the progress bar, the page has the skill check.
client_scripts {
    'lib/client.lua',
    'client/main.lua',
}

server_script 'server/main.lua'

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/vanta.css',
    'html/hotdog.css',
    'html/app.js',
}

dependency 'vanta-core'
