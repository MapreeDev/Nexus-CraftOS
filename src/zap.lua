-- zap: sobe o servidor do Zap neste computador. uso: zap [porta]      Ctrl+T sai
local get = assert(loadfile("/nexus/get.lua", nil, _ENV))()
for _, part in ipairs{"node", "zap"} do
  local ok, why = get.need(part)
  if not ok then printError(why) return 1 end
end
local node = assert(loadfile("/nexus/node/init.lua", nil, _ENV))("/nexus")
return node({"/nexus/zap/server.js", (...) or "80", "/zap/dados"})
