-- doom: plays Doom (the game runs on the nexus-relay)
-- usage: doom      arrows/WASD move, Ctrl or F shoots, space or E uses, Backspace opens the menu; hold Q to exit
NEXUS_DIR = "/" .. fs.combine(fs.getDir(shell.getRunningProgram()), "nexus") -- here or on a disk
local get = assert(loadfile(NEXUS_DIR .. "/get.lua", nil, _ENV))()
return get.run(function(...)
  local ok, why = get.need("doom")
  if ok then why = assert(loadfile(NEXUS_DIR .. "/doom.lua", nil, _ENV))().run() end
  if why then printError(why) end
end, ...)
