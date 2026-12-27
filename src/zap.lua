-- zap: starts the Zap server on this computer. usage: zap [port]      Ctrl+T exits
NEXUS_DIR = "/" .. fs.combine(fs.getDir(shell.getRunningProgram()), "nexus") -- here or on a disk
local get = assert(loadfile(NEXUS_DIR .. "/get.lua", nil, _ENV))()
for _, part in ipairs{"node", "zap"} do
  local ok, why = get.need(part)
  if not ok then printError(why) return 1 end
end
local node = assert(loadfile(NEXUS_DIR .. "/node/init.lua", nil, _ENV))(NEXUS_DIR)
return node({NEXUS_DIR .. "/zap/server.js", (...) or "80", "/zap/dados"})
