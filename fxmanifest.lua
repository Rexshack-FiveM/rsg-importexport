fx_version 'cerulean'
game 'gta5'
name 'rsg-importexport'
author 'RexShack'
version '1.0.1'
repository 'https://github.com/Rexshack-FiveM/rsg-importexport'
description 'RSG import and export company for FiveM for GTA V Enhanced: one player owned company sells, buys, imports and exports goods, and its drivers deliver and collect every order'
shared_scripts { '@rsg-core/shared/locale.lua', '@rsg-core/shared/callback.lua', 'shared/config.lua', 'shared/places.lua' }
client_scripts { 'client/main.lua', 'client/page.lua', 'client/inside.lua', 'client/runs.lua' }
server_scripts { '@oxmysql/lib/MySQL.lua', '@rsg-core/shared/economy.lua', 'server/main.lua', 'server/orders.lua', 'server/company.lua', 'server/customers.lua', 'server/room.lua', 'server/runs.lua' }
ui_page 'html/index.html'
files { 'html/*', 'locales/*.json' }
dependencies { 'rsg-core', 'rsg-inventory', 'oxmysql' }
