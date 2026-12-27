-- node: JavaScript no computador (sem tela de navegador)
-- uso: node arquivo.js [argumentos]   node -e "codigo"   node (REPL)      Ctrl+T sai
local ok, why = assert(loadfile("/nexus/get.lua", nil, _ENV))().need("node")
if not ok then printError(why) return 1 end
local node = assert(loadfile("/nexus/node/init.lua", nil, _ENV))("/nexus")
return node({...})
