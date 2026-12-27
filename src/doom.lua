-- doom: joga o Doom (o jogo roda no nexus-relay)
-- uso: doom      setas/WASD andam, Ctrl ou F atira, espaço ou E usa, Backspace abre o menu; Q segurado sai
NEXUS_DIR = "/" .. fs.combine(fs.getDir(shell.getRunningProgram()), "nexus") -- here or on a disk
local ok, why = assert(loadfile(NEXUS_DIR .. "/get.lua", nil, _ENV))().need("doom")
if ok then why = assert(loadfile(NEXUS_DIR .. "/doom.lua", nil, _ENV))().run() end
if why then printError(why) end
