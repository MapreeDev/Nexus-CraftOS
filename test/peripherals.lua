-- peripherals page: opened from the home page, lists everything attached and follows what is plugged in or out
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
http.get = function() return nil, "no network" end
http.request = function() return true end
local attached = {right = {"monitor"}, speaker_0 = {"speaker"}, ["minecraft:chest_0"] = {"minecraft:chest", "inventory"}, top = {"modem"}, ["odd<b>"] = {"mod:thing"}}
peripheral.getNames = function() local r = {} for name in pairs(attached) do r[#r + 1] = name end return r end
peripheral.getType = function(name) if attached[name] then return unpack(attached[name]) end end
peripheral.hasType = function(name, kind)
  for _, k in ipairs(attached[name] or {}) do if k == kind then return true end end
  return false
end
PC.w, PC.h = 51, 19
local function text(m) local r = {} for y = 1, m.h do r[y] = m.rows[y] and m.rows[y][1] or "" end return table.concat(r, "\n") end
local function find(m, w) for y = 2, m.h - 1 do local x = m.rows[y] and m.rows[y][1]:find(w, 1, true) if x then return x, y end end end
local function sees(w) assert(find(PC, w), "failed: missing " .. w .. "\n" .. text(PC)) end
local function row(name, kind)
  local _, y = find(PC, name)
  assert(y and PC.rows[y][1]:find(kind, 1, true), "failed: " .. name .. " is not shown as " .. kind .. "\n" .. text(PC))
end
local function tap(w)
  local x, y = find(PC, w)
  assert(x, "failed: nothing to tap: " .. w .. "\n" .. text(PC))
  Q[#Q + 1] = {"mouse_click", 1, x, y} Q[#Q + 1] = {"mouse_up", 1, x, y}
end
-- the browser waits for the events to stop before it looks again
local timers, id = {}, 0
os.startTimer = function(s) id = id + 1 if s == 0.6 then timers[#timers + 1] = id end return id end
os.cancelTimer = function() end
local function settle() assert(#timers > 0, "failed: no timer") Q[#Q + 1] = {"timer", timers[#timers]} end
local n, t = 0, os.clock()
local steps = {
  function()
    local fx, fy = find(PC, "Arquivos")
    local px, py = find(PC, "Perif\233ricos")
    assert(px and py == fy and px > fx, "failed: Perif\233ricos is not beside Arquivos\n" .. text(PC))
    -- a monitor two blocks wide (36 columns): no button is cut
    for _, w in ipairs{"V\237deo", "Arquivos", "Perif\233ricos", "NexusNet", "Doom", "Rede"} do assert(find(MON, w), "failed: " .. w .. " cut on the small monitor\n" .. text(MON)) end
    tap("Perif\233ricos") end,
  function()
    row("right", "monitor") row("speaker_0", "alto-falante") row("top", "modem")
    sees("minecraft:chest_0") sees("minecraft:chest, invent\225rio") -- two lines on the narrow screen
    row("odd<b>", "mod:thing")
    attached.printer_0, attached.speaker_0 = {"printer"}, nil
    Q[#Q + 1] = {"peripheral", "printer_0"} Q[#Q + 1] = {"peripheral_detach", "speaker_0"} end,
  settle,
  function()
    row("printer_0", "impressora")
    assert(not find(PC, "speaker_0"), "failed: the detached speaker is still there\n" .. text(PC))
    attached = {}
    Q[#Q + 1] = {"peripheral_detach", "right"} end,
  settle,
  function() sees("Nenhum perif\233rico") Q[#Q + 1] = {"mouse_click", 1, 2, 1} end,
  function() sees("Buscar ou") end,
}
function IDLE()
  if #Q > 0 then return table.remove(Q, 1) end
  if os.clock() - t < 0.4 then return {"idle"} end
  n, t = n + 1, os.clock()
  if not steps[n] then return nil end
  steps[n]()
  return table.remove(Q, 1) or {"idle"}
end
assert(loadfile("/nexus/web.lua"))()
assert(n > #steps, "failed: stopped early")
print("PERIPHERALS OK")
