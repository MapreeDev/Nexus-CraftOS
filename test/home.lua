-- home page: everything in view, no scrolling, on the computer and the monitor; the search bar opens the address bar
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
http.get = function() return nil, "sem rede" end
http.request = function() return true end
local WANT = {"Nexus", "Buscar ou abrir um site", "V\237deo", "Arquivos", "Perif\233ricos", "Aparelhos", "NexusNet", "Doom", "Rede", "YouTube", "SoundCloud", "Wikip\233dia", "Minecraft Wiki", "CC: Tweaked", "Hacker News", "DuckDuckGo"}
local function text(m) local r = {} for y = 2, m.h - 1 do r[y - 1] = m.rows[y] and m.rows[y][1] or "" end return table.concat(r, "\n") end
local function find(m, w) for y = 2, m.h - 1 do local x = m.rows[y] and m.rows[y][1]:find(w, 1, true) if x then return x, y end end end
MON = nil MONS.right.w, MONS.right.h = 164, 52 PC.w, PC.h = 51, 19
local n, t = 0, os.clock()
local steps = {
  function()
    for name, m in pairs{computador = PC, monitor = MONS.right} do
      for i, w in ipairs(WANT) do if not (i == 1) then assert(find(m, w), "failed: " .. w .. " out of view on " .. name .. "\n" .. text(m)) end end
      shot(m, "home-" .. name)
    end
    local x, y = find(PC, "Buscar ou")
    Q[#Q + 1] = {"mouse_click", 1, x + 2, y} end,
  function() for c in ("abc"):gmatch(".") do Q[#Q + 1] = {"char", c} end end,
  function() assert(PC.rows[1][1]:find("abc", 1, true), "failed: the search did not open the bar: " .. PC.rows[1][1])
    local x, y = find(PC, "Doom")
    Q[#Q + 1] = {"mouse_click", 1, x + 1, y} end,
  function() -- no relay: goes back to the full page and says why
    assert(PC.rows[PC.h][1]:find("Doom precisa do nexus-relay", 1, true), "failed: no reason for Doom: " .. PC.rows[PC.h][1])
    for name, m in pairs{computador = PC, monitor = MONS.right} do assert(find(m, "YouTube"), "failed: the page did not come back on " .. name) end end,
}
function IDLE()
  if #Q > 0 then return table.remove(Q, 1) end
  if os.clock() - t < 0.4 then return {"nada"} end
  n, t = n + 1, os.clock()
  if not steps[n] then return nil end
  steps[n]()
  return table.remove(Q, 1) or {"nada"}
end
assert(loadfile("/nexus/web.lua"))()
assert(n > #steps, "failed: stopped early")
-- without a server on the network, Zap does not show; with one, it shows without removing anything from view, and a tap opens it
assert(not find(PC, "Zap"), "failed: Zap without a server")
local SERVER = 7
rednet = {isOpen = function() return true end, open = function() end, send = function() return true end,
  lookup = function(protocol) return protocol == "nexus-zap" and SERVER or nil end}
local asked = {}
http.request = function(o) asked[#asked + 1] = o.url return true end
n, t = 0, os.clock()
steps = {
  function()
    for name, m in pairs{computador = PC, monitor = MONS.right} do
      assert(find(m, "Zap"), "failed: no Zap on " .. name .. "\n" .. text(m))
      for i, w in ipairs(WANT) do if i > 1 then assert(find(m, w), "failed: " .. w .. " out of view on " .. name .. " with Zap\n" .. text(m)) end end
      shot(m, "home-zap-" .. name)
    end
    local x, y = find(PC, "Zap")
    Q[#Q + 1] = {"mouse_click", 1, x, y} Q[#Q + 1] = {"mouse_up", 1, x, y} end,
  function() assert(PC.rows[1][1]:find("pc7", 1, true), "failed: the tap did not open Zap: " .. PC.rows[1][1]) end,
}
assert(loadfile("/nexus/web.lua"))()
assert(n > #steps, "failed: stopped early with Zap")
-- Doom opens with the browser's bar: < comes back to the home page, R starts it again, the address leaves with the bar open
local opened = 0
nexus_doom = {request = function(path)
  if path == "/doom/open" then
    opened = opened + 1
    Q[#Q + 1] = {"nexus_doom_response", opened, 200, "ab12"}
    return opened
  end
  return 0 -- frames and close: no reply needed here
end}
peripheral.hasType = function(_, kind) return kind == "monitor" end
for _, m in ipairs{PC, MONS.right} do
  m.isColour, m.getPaletteColour = function() return true end, function() return 0, 0, 0 end
end
local function play() local x, y = find(PC, "Doom") assert(x, "failed: no Doom button") Q[#Q + 1] = {"mouse_click", 1, x + 1, y} end
local function playing() assert(PC.rows[1][1]:find("^ < > R Doom") and not find(PC, "YouTube"), "failed: Doom without the bar: " .. PC.rows[1][1]) end
n, t = 0, os.clock()
steps = {
  play,
  function() playing() Q[#Q + 1] = {"mouse_click", 1, 7, 1} end,
  function() playing() assert(opened == 2, "failed: R did not start again: " .. opened) Q[#Q + 1] = {"mouse_click", 1, 2, 1} end,
  function() assert(find(PC, "YouTube") and find(MONS.right, "YouTube"), "failed: < did not come back to the home page") play() end,
  function() playing() Q[#Q + 1] = {"mouse_click", 1, 30, 1} end,
  function() for c in ("abc"):gmatch(".") do Q[#Q + 1] = {"char", c} end end,
  function() assert(find(PC, "YouTube") and PC.rows[1][1]:find("abc", 1, true), "failed: the address did not open: " .. PC.rows[1][1]) end,
}
assert(loadfile("/nexus/web.lua"))()
assert(n > #steps, "failed: stopped early with Doom")
nexus_doom = nil
-- the 132x48 computer: everything in view, and Rede opens the list of .local sites
PC.w, PC.h = 132, 48
rednet.broadcast = function() end
os.getComputerID = function() return 1 end
n, t = 0, os.clock()
steps = {
  function()
    for i, w in ipairs(WANT) do if i > 1 then assert(find(PC, w), "failed: " .. w .. " out of view at 132x48\n" .. text(PC)) end end
    shot(PC, "home-132x48")
    local x, y = find(PC, "Rede")
    Q[#Q + 1] = {"mouse_click", 1, x + 1, y} Q[#Q + 1] = {"mouse_up", 1, x + 1, y} end,
  function() end,
  function() assert(find(PC, "Nenhum site .local"), "failed: Rede did not open\n" .. PC.rows[1][1] .. "\n" .. text(PC)) end,
}
assert(loadfile("/nexus/web.lua"))()
assert(n > #steps, "failed: stopped early at 132x48")
-- the language item turns the whole page to English and back, and the choice is kept
PC.w, PC.h = 51, 19
local saves = 0
settings.save = function() saves = saves + 1 end
n, t = 0, os.clock()
steps = {
  function()
    local x, y = find(PC, "Idioma/Language")
    assert(x, "failed: no language item\n" .. text(PC))
    Q[#Q + 1] = {"mouse_click", 1, x, y} Q[#Q + 1] = {"mouse_up", 1, x, y} end,
  function()
    for _, w in ipairs{"Search or open a site", "Files", "Network", "Wikipedia", "version ", "Idioma/Language"} do
      assert(find(PC, w), "failed: " .. w .. " not in English\n" .. text(PC))
    end
    assert(settings.get("nexus.lang") == "en" and saves == 1, "failed: choice not saved")
    local x, y = find(PC, "Idioma/Language")
    Q[#Q + 1] = {"mouse_click", 1, x, y} Q[#Q + 1] = {"mouse_up", 1, x, y} end,
  function() assert(find(PC, "Buscar ou abrir um site") and settings.get("nexus.lang") == "pt", "failed: not back to Portuguese\n" .. text(PC)) end,
}
assert(loadfile("/nexus/web.lua"))()
assert(n > #steps, "failed: stopped early at the language item")
print("HOME OK")
