-- node: JavaScript no computador (sem tela de navegador)
-- uso: node arquivo.js [argumentos]   node -e "codigo"   node (REPL)      Ctrl+T sai
local node = assert(loadfile("/nexus/node/init.lua", nil, _ENV))("/nexus")
return node({...})
