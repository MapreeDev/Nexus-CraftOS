-- zap: makes this computer the Zap server. usage: zap [port]      Ctrl+T exits
--      zap off: Nexus no longer starts it
NEXUS_DIR = "/" .. fs.combine(fs.getDir(shell.getRunningProgram()), "nexus") -- here or on a disk
local get = assert(loadfile(NEXUS_DIR .. "/get.lua", nil, _ENV))()
return get.run(function(...)
  for _, part in ipairs{"node", "zap"} do
    local ok, why = get.need(part)
    if not ok then printError(why) return 1 end
  end
  local t = assert(loadfile(NEXUS_DIR .. "/i18n.lua", nil, _ENV))(NEXUS_DIR).t
  local services = assert(loadfile(NEXUS_DIR .. "/node/services.lua", nil, _ENV))(NEXUS_DIR)
  if (...) == "off" then
    local ok, why = pcall(services.remove, "zap")
    if not ok then printError(why) return 1 end
    print(t("zap.off"))
    return
  end
  -- from now on Nexus starts it on this computer (config.json); the others are only clients
  local args = {(...) or "80", "/zap/dados"}
  local ok, why = pcall(services.add, "zap", {run = "zap/server.js", args = args})
  if not ok then printError(why) -- a broken config.json: Zap still runs here
  elseif services.running() then
    services.restart("zap")
    print(t("zap.background"))
    return
  else print(t("zap.registered")) end
  local node = assert(loadfile(NEXUS_DIR .. "/node/init.lua", nil, _ENV))(NEXUS_DIR)
  return node({NEXUS_DIR .. "/zap/server.js", args[1], args[2]})
end, ...)
