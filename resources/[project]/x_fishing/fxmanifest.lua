fx_version 'cerulean'
game 'gta5'

description 'x_fishing - Advanced Fishing System (QBCore)'
version '0.1.0'

shared_script 'config/config.lua'
shared_script 'config/fish.lua'
shared_script 'config/gear.lua'
shared_script 'config/regions.lua'
shared_script 'config/levels.lua'

server_scripts {
  'server/framework.lua',
  'server/db.lua',
  'server/commands.lua',
  'server/main.lua'
}

client_scripts {
  'client/main.lua'
}

dependencies {
  'x_core',
  'x_ui',
  'x_inventory'
}

-- no NUI here; NUI hosted by x_ui resource as requested
