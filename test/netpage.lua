-- NexusNet page: the real browser opens it, shows the state and asks for the install
_ENV = _ENV or _G
dofile("test/sim.lua")
local fails, show = 0, print
local function eq(a, b, m) if a ~= b then fails = fails + 1 show("FAILED " .. m .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end end
local INSTALL = "https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/nexusnet/install.lua"
http.request = function() return true end
local installer
http.get = function(o)
  if o == INSTALL then
    if not installer then return nil, "sem rede" end
    return {readAll = function() return installer end, close = function() end}
  end
  return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, getResponseCode = function() return 200 end, close = function() end,
    readAll = function() return '<title>Mal</title><p><a href="browser:net:lab">CLIQUE</a><p><a href="browser:nexusnet">ABRE</a>' end}
end
local files = {}
fs = {exists = function() return false end, open = function(p, m)
    if m == "r" then return files[p] and {readAll = function() return files[p] end, close = function() end} end
    return {write = function() end, close = function() end}
  end,
  list = function() return {"funcionou.txt", "<b>x"} end}
textutils = {unserialize = function(s) return assert(load("return " .. s))() end}

local function find(t, s)
  for y = 1, t.h do
    local x = t.rows[y] and t.rows[y][1]:find(s, 1, true)
    if x then return x, y end
  end
end
local function send(...) for _, e in ipairs{...} do Q[#Q + 1] = e end coroutine.yield(true) end
local function touch(s)
  local x, y = find(PC, s)
  if not x then eq(nil, s, "could not find to touch") return end
  send({"mouse_click", 1, x, y})
end
local function typed(s)
  local ev = {}
  for c in s:gmatch(".") do ev[#ev + 1] = {"char", c} end
  ev[#ev + 1] = {"key", "enter"}
  send(unpack(ev))
end
-- runs the browser until the step ends or it leaves
local printed
local function browse(steps, ...)
  local script, over = coroutine.wrap(function() coroutine.yield(true) steps() end), false
  Q = {}
  function IDLE()
    if over then return end
    if not script() then over = true return end
    return table.remove(Q, 1) or {"nada"}
  end
  local out, p, pe = {}, print, printError
  print = function(s) out[#out + 1] = tostring(s) end
  printError = print
  local ok, r = pcall(assert(loadfile("/nexus/web.lua")), ...)
  print, printError = p, pe
  printed = table.concat(out, "\n")
  eq(ok, true, "browser: " .. tostring(r))
  return r
end

ASKED = nil
installer = "ASKED = ..."
local r = browse(function()
  -- external page does not install nor open the NexusNet page
  typed("mal.test")
  touch("CLIQUE")
  eq(find(PC, "CLIQUE") ~= nil, true, "stays on the external page")
  touch("ABRE")
  eq(find(PC, "ABRE") ~= nil, true, "external does not open NexusNet")
  for _ = 1, 3 do send({"mouse_click", 1, 2, 1}) end -- there the fake links become normal addresses
  touch("NexusNet")
  eq(find(PC, "Este PC \233 o LAB") ~= nil, true, "LAB button")
  eq(find(PC, "Criar o shared neste PC") ~= nil, true, "PC button")
  shot(PC, "netpage")
  touch("Criar o shared")
  eq("did not leave", nil, "touch the button")
end)
eq(ASKED, "pc", "installs as PC")
eq(r, nil, "does not ask to update NexusNet")

ASKED = nil
browse(function() touch("Este PC \233 o LAB") eq("did not leave", nil, "LAB button") end, "nexusnet")
eq(ASKED, "lab", "installs as LAB, opening via 'nexus nexusnet'")

-- already installed: shows the current state, reread on reload
files["/nexusnet.cfg"] = '{role="client"}'
files["/nexusnet.status"] = '{text="Procurando"}'
installer = nil
browse(function()
  typed("NexusNet")
  eq(find(PC, "Procurando") ~= nil, true, "state")
  eq(find(PC, "funcionou.txt, <b>x") ~= nil, true, "files, not turned into HTML")
  eq(find(PC, "Criar o shared"), nil, "already created")
  files["/nexusnet.status"] = '{text="Conectado ao LAB (ID 1)"}'
  send({"mouse_click", 1, 6, 1})
  eq(find(PC, "Conectado ao LAB (ID 1)") ~= nil, true, "new state")
  touch("Tornar este PC o LAB")
end)
eq(printed:find("sem rede") ~= nil, true, "shows the error")

files["/nexusnet.cfg"] = '{role="server"}'
browse(function()
  eq(find(PC, "Deixar de ser o LAB") ~= nil, true, "LAB can become PC")
  eq(find(PC, "Tornar este PC"), nil, "already the LAB")
end, "nexusnet")

print(fails == 0 and "NETPAGE OK" or fails .. " failures")
