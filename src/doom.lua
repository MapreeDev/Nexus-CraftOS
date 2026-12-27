-- doom: joga o Doom (o jogo roda no nexus-relay)
-- uso: doom      setas/WASD andam, Ctrl ou F atira, espaço ou E usa, Backspace abre o menu; Q segurado sai
local why = assert(loadfile("/nexus/doom.lua", nil, _ENV))().run()
if why then printError(why) end
