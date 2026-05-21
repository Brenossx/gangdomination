fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'Brenossx'
description 'FiveM gang territory domination with ambient NPC zones, synchronized recruitment, attack waves, smart blips and persistent ownership.'
version '1.1.0'

dependencies {
    'ox_lib',
    'ox_target'
}

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua'
}

client_scripts {
    'client/main.lua'
}

server_scripts {
    'server/main.lua'
}

files {
    'data/zones.json'
}
