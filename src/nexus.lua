-- Nexus: browser for CraftOS
-- usage: nexus [site or search] | nexus update | nexus speaker      Ctrl+T exits
local args = {...}
NEXUS_DIR = "/" .. fs.combine(fs.getDir(shell.getRunningProgram()), "nexus") -- here or on a disk
local t = assert(loadfile(NEXUS_DIR .. "/i18n.lua", nil, _ENV))(NEXUS_DIR).t
local INSTALL = "https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/install.lua"

-- runs the published installer; it downloads everything before writing
local function update()
  print(t("launcher.updating"))
  local r, err = http.get(INSTALL)
  if not r then error(t("launcher.no_installer", {err = tostring(err)}), 0) end
  local src = r.readAll()
  r.close()
  assert(load(src, "@install.lua", "t", _ENV))()
end

if #args == 1 and args[1] == "update" then
  local done, why = pcall(update)
  if not done and why ~= "Terminated" then
    printError(why)
    print(t("launcher.keeping_installed"))
  end
  return
end

-- this computer plays the sound another one sends
local function speaker() return assert(loadfile(NEXUS_DIR .. "/speaker.lua", nil, _ENV))(NEXUS_DIR, t) end
if #args == 1 and args[1] == "speaker" then return speaker() end

local tries = 0
while tries < 5 do
  local f, err = loadfile(NEXUS_DIR .. "/web.lua", nil, _ENV)
  if not f then printError(err) return end
  local ok, e = pcall(f, table.unpack(args))
  assert(loadfile(NEXUS_DIR .. "/get.lua", nil, _ENV))().release() -- closed: its parts may leave a full disk
  if ok and e == "speaker" then return speaker() end
  if e == "Terminated" or ok and e ~= "update" and e ~= "reopen" then return end
  if e == "reopen" then -- already updated: just open again
    args = {}
  elseif ok then -- "Update" button of the home page
    args = {}
    local done, why = pcall(update)
    if why == "Terminated" then return end
    if not done then
      printError(why)
      print(t("launcher.keeping_installed"))
      sleep(3)
    end
  else
    tries = tries + 1
    printError(e)
    print(t("launcher.reopening"))
    sleep(3)
  end
end
