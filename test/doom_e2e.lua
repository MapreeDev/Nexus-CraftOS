-- src/nexus/doom.lua de verdade contra um relay por HTTP (relay/test.sh, com o Doom falso).
--   luajit test/doom_e2e.lua http://127.0.0.1:porta
-- Com um jogo de verdade, grava o que o monitor mostraria em test/out/doom_*.png:
--   luajit test/doom_e2e.lua http://127.0.0.1:porta fotos
local base, photos = ...
assert(base, "uso: luajit test/doom_e2e.lua http://127.0.0.1:porta [fotos]")
dofile("test/sim.lua")
local ffi = require("ffi")
ffi.cdef("int usleep(unsigned int); struct tv { long s; long us; }; int gettimeofday(struct tv *, void *);")
local tv = ffi.new("struct tv")
local function now() ffi.C.gettimeofday(tv, nil) return tonumber(tv.s) + tonumber(tv.us) / 1e6 end
local say = io.write
os.getComputerID = function() return 3 end
settings = {get = function(name) if name == "nexus.lang" then return "pt" end return base end}
MON.w, MON.h = 164, 52
for _, t in ipairs{PC, MON} do
  t.isColour = function() return true end
  t.getPaletteColour = function() return 0, 0, 0 end
  t.getTextScale = function() return 1 end
end
local heard = 0
local speaker = {playAudio = function(b) heard = heard + #b return true end, stop = function() end}
peripheral = {getNames = function() return {"right", "back"} end, hasType = function(n, k) return k == (n == "back" and "speaker" or "monitor") end,
  wrap = function(n) return n == "back" and speaker or MON end}
package.preload["cc.audio.dfpwm"] = function()
  return {make_decoder = function() return function(s) local t = {} for i = 1, #s * 8 do t[i] = 0 end return t end end}
end

-- http.request assincrono de verdade: um curl em segundo plano por pedido
local flying, timers, ids = {}, {}, 0
http.request = function(o)
  local tmp = os.tmpname()
  os.execute(("(curl -s -m 40 -o '%s.out' -w '%%{http_code}' '%s' >'%s.tmp'; mv '%s.tmp' '%s.code') >/dev/null 2>&1 &")
    :format(tmp, o.url, tmp, tmp, tmp))
  flying[#flying + 1] = {url = o.url, tmp = tmp}
end
os.startTimer = function(d) ids = ids + 1 timers[ids] = now() + d return ids end
local function read(path)
  local f = io.open(path, "rb")
  if not f then return end
  local s = f:read("*a")
  f:close()
  return s
end

local frames, started, steps, due = 0, now(), {}, nil
local function step(after, fn) steps[#steps + 1] = {after = after, fn = fn} end
os.pullEvent = function()
  while true do
    assert(now() - started < 50, "demorou demais")
    local st = steps[1]
    if st and frames > 0 then
      due = due or now() + st.after
      if now() >= due then
        table.remove(steps, 1)
        due = nil
        local e = {st.fn()}
        if e[1] then return unpack(e) end
      end
    end
    for id, at in pairs(timers) do
      if now() >= at then timers[id] = nil return "timer", id end
    end
    for i, r in ipairs(flying) do
      local code = tonumber(read(r.tmp .. ".code") or "")
      if code then
        table.remove(flying, i)
        local body = read(r.tmp .. ".out") or ""
        for _, e in ipairs{"", ".out", ".code"} do os.remove(r.tmp .. e) end
        local h = {getResponseCode = function() return code end, readAll = function() return body end, close = function() end}
        if r.url:find("/doom/f?", 1, true) and code == 200 then frames = frames + 1 end
        if code == 0 then return "http_failure", r.url, "Could not connect" end
        if code >= 400 then return "http_failure", r.url, "HTTP " .. code, h end
        return "http_success", r.url, h
      end
    end
    ffi.C.usleep(2000)
  end
end

local function key(name) return function() return "key", name, false end end
local function up(name) return function() return "key_up", name end end
local function hold(name, seconds, after)
  step(after or 0.05, key(name))
  step(seconds, up(name))
end
local function photo(name, after) step(after or 0.3, function() shot(MON, "doom_" .. name) end) end

if photos then
  photo("titulo", 1.5)
  hold("backspace", 0.15, 0.3)
  photo("menu", 0.8)
  hold("enter", 0.15) hold("enter", 0.15, 0.4) hold("enter", 0.15, 0.4) -- novo jogo, episodio, dificuldade
  photo("e1m1", 2.5)
  -- atraso da tecla no jogo de verdade: virar parado, do key ao primeiro quadro diferente
  for _ = 1, 5 do
    local before, at
    local function view() local r = {} for y = 1, 40 do r[y] = MON.rows[y][1] .. MON.rows[y][3] end return table.concat(r) end
    local function wait()
      if view() == before then table.insert(steps, 1, {after = 0.001, fn = wait})
      else say(("atraso da tecla: %.0f ms\n"):format((now() - at) * 1000)) end
    end
    step(0.4, function() before, at = view(), now() return "key", "left", false end)
    step(0, wait)
    step(0.05, up("left"))
  end
  hold("w", 1.5) photo("andando", 0.1)
  hold("left", 0.5) hold("w", 1.0) photo("andando2", 0.1)
  step(0.1, key("leftCtrl")) photo("atirando", 0.25) step(0.05, up("leftCtrl"))
  step(0.3, function() shot(PC, "doom_computador") end)
  hold("backspace", 0.15, 0.2)
  photo("menu_no_jogo", 0.6)
  local first, at
  step(0, function() first, at = frames, now() end)
  step(3, function() say(("quadros por segundo no menu: %.1f\n"):format((frames - first) / (now() - at))) end)
  hold("backspace", 0.15, 0.1)
  hold("right", 3, 0.3)
  step(0, function() first, at = frames, now() end)
  step(0.0, key("left"))
  step(3, function() say(("quadros por segundo girando: %.1f\n"):format((frames - first) / (now() - at))) return "key_up", "left" end)
else
  -- o Doom falso: a esquerda e vermelha e fica verde com uma tecla apertada
  local function left() local c = MON.rows[20][3]:sub(31, 31) return MON.pal[tonumber(c, 16) + 1] end
  local function green(c) return math.floor(c / 256) % 256 > math.floor(c / 65536) end
  local at
  step(0.3, function() assert(not green(left()), "comecou verde") at = now() return "key", "w", false end)
  local function wait()
    if green(left()) then
      local ms = (now() - at) * 1000
      say(("atraso da tecla: %.0f ms\n"):format(ms))
      assert(ms < 150, "atraso")
    else
      table.insert(steps, 1, {after = 0.001, fn = wait})
    end
  end
  step(0, wait)
  step(0.2, up("w"))
  step(0.1, function() assert(PC.rows[19][1]:find("Health 75%  Armor 20%", 1, true), "placar em texto: " .. PC.rows[19][1]) end)
  step(0.1, key("leftCtrl")) -- o Doom falso toca um som
  step(0.3, up("leftCtrl"))
end
step(0.3, function() return "key", "q", false end)

local why = assert(loadfile("src/nexus/doom.lua"))().run()
assert(not why, why)
assert(#steps == 0 and frames > 3, "nao chegou ao fim: " .. #steps .. " passos, " .. frames .. " quadros")
ffi.C.usleep(200000) -- o pedido de fechar
for _, r in ipairs(flying) do for _, e in ipairs{"", ".out", ".code", ".tmp"} do os.remove(r.tmp .. e) end end
assert(heard > 2000, "sem som: " .. heard)
say(("som tocado: %.1f s\n"):format(heard / 48000))
say("OK\n")
