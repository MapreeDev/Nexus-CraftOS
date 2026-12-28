-- Nexus: browser for CraftOS
-- usage: nexus [site or search] | nexus update [all] | nexus join [central] | nexus leave | nexus ssh [device] | nexus name <number> <name> | nexus speaker      Ctrl+T exits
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

-- one computer updates the others (nexus/fleet.lua)
local function fleet() return assert(loadfile(NEXUS_DIR .. "/fleet.lua", nil, _ENV))(nil, t) end
if args[1] == "fleet" and (#args == 1 or #args == 2 and args[2] == "first") then return fleet().run(args[2] == "first") end
if #args == 2 and args[1] == "update" and args[2] == "all" then
  if fleet().central() ~= os.getComputerID() then printError(t("fleet.not_central")) return end
  os.queueEvent("nexus_fleet", "order")
  print(t("fleet.ordered"))
  return
end
if args[1] == "join" and (#args == 1 or #args == 2 and tonumber(args[2])) then
  local joined, why = fleet().join(tonumber(args[2]))
  if not joined then printError(why) return end
  sleep(2)
  os.reboot()
  return
end
if #args == 1 and args[1] == "leave" then
  fleet().leave()
  print(t("fleet.left"))
  return
end

-- the central opens the terminal of a device, or names it (nexus/remote.lua)
local function remote() return assert(loadfile(NEXUS_DIR .. "/remote.lua", nil, _ENV))(nil, t) end
local function control(what, who, name)
  if fleet().central() ~= os.getComputerID() then return nil, t("fleet.not_central") end
  local R, id, known = remote(), tonumber(who), nil
  if what == "ssh" or id ~= os.getComputerID() then
    id, known = R.find(who)
    if not id then return nil, known end
  end
  if what == "ssh" then return R.open(id, known) end
  if not name then
    print(t("remote.new_name", {pc = "pc" .. ("%.0f"):format(id)}))
    name = read()
    if name == "" then return true end
  end
  return R.rename(id, name)
end
if args[1] == "ssh" and #args <= 2 or args[1] == "name" and #args >= 3 and tonumber(args[2]) then
  local done, why = control(args[1], args[2], args[3] and table.concat(args, " ", 3))
  if not done then printError(why) elseif args[1] == "name" then print(t("remote.named")) end
  return
end

-- this computer plays the sound another one sends; "reload": Nexus was updated meanwhile
local function speaker()
  repeat local e = assert(loadfile(NEXUS_DIR .. "/speaker.lua", nil, _ENV))(NEXUS_DIR, t) until e ~= "reload"
end
if #args == 1 and args[1] == "speaker" then return speaker() end

local tries = 0
while tries < 5 do
  local f, err = loadfile(NEXUS_DIR .. "/web.lua", nil, _ENV)
  if not f then printError(err) return end
  local ok, e = pcall(f, table.unpack(args))
  assert(loadfile(NEXUS_DIR .. "/get.lua", nil, _ENV))().release() -- closed: its parts may leave a full disk
  if ok and e == "speaker" then return speaker() end
  if ok and e == "restart" then os.reboot() return end
  local what, id = (ok and type(e) == "string" and e or ""):match("^(%a+):(%d+)$") -- from the page of the devices
  if what then
    term.clear()
    term.setCursorPos(1, 1)
    local fine, done, why = pcall(control, what == "open" and "ssh" or what, id)
    if not (fine and done) then
      printError(fine and why or done)
      sleep(3)
    end
    e = "reopen"
  end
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
