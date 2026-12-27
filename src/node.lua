-- node: JavaScript no computador (sem tela de navegador)
-- uso: node arquivo.js [argumentos]   node -e "codigo"   node (REPL)      Ctrl+T sai
NEXUS_DIR = "/" .. fs.combine(fs.getDir(shell.getRunningProgram()), "nexus") -- here or on a disk
local ok, why = assert(loadfile(NEXUS_DIR .. "/get.lua", nil, _ENV))().need("node")
if not ok then printError(why) return 1 end
local node = assert(loadfile(NEXUS_DIR .. "/node/init.lua", nil, _ENV))(NEXUS_DIR)
return node({...})
