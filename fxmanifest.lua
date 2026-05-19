fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'ZL'
description 'Gang territory domination with living NPC zones, recruitment and wave attacks.'
version '1.0.0'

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
