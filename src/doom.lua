-- doom: joga o Doom (o jogo roda no nexus-relay)
-- uso: doom      setas/WASD andam, Ctrl ou F atira, espaço ou E usa, Backspace abre o menu; Q segurado sai
local ok, why = assert(loadfile("/nexus/get.lua", nil, _ENV))().need("doom")
if ok then why = assert(loadfile("/nexus/doom.lua", nil, _ENV))().run() end
if why then printError(why) end
