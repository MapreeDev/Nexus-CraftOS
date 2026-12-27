-- node: JavaScript on the computer (without a browser screen)
-- usage: node file.js [arguments]   node -e "code"   node (REPL)      Ctrl+T exits
NEXUS_DIR = "/" .. fs.combine(fs.getDir(shell.getRunningProgram()), "nexus") -- here or on a disk
local get = assert(loadfile(NEXUS_DIR .. "/get.lua", nil, _ENV))()
return get.run(function(...)
  local ok, why = get.need("node")
  if not ok then printError(why) return 1 end
  local node = assert(loadfile(NEXUS_DIR .. "/node/init.lua", nil, _ENV))(NEXUS_DIR)
  return node({...})
end, ...)
