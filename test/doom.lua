-- src/nexus/doom.lua against a fake relay: drawing, keys, touch, sound, quit and errors
dofile("test/env.lua")
dofile("test/sim.lua")
unpack = table.unpack or unpack
local function check(ok, what) if not ok then error("failed: " .. tostring(what), 2) end end

-- what the sim does not have
local function complete(t, scale)
  t.getPaletteColour = function(c)
    local v = t.pal[math.floor(math.log(c) / math.log(2) + 0.5) + 1] or 0x101010 * (c % 15)
    return math.floor(v / 65536) / 255, math.floor(v / 256) % 256 / 255, v % 256 / 255
  end
  t.setPaletteColour = function(c, r, g, b)
    if g then r = math.floor(r * 255 + 0.5) * 65536 + math.floor(g * 255 + 0.5) * 256 + math.floor(b * 255 + 0.5) end
    t.pal[math.floor(math.log(c) / math.log(2) + 0.5) + 1] = r
  end
  t.isColour = function() return true end
  t.scale = scale
  t.getTextScale = function() return t.scale end
  t.setTextScale = function(s) t.scale = s if t ~= PC then t.w, t.h = s == 0.5 and 164 or 82, s == 0.5 and 52 or 26 end end
  t.clear = function() t.rows = {} end
  for i = 0, 15 do t.setPaletteColour(2 ^ i, 0x010101 * i) end
end
complete(PC, 1)
complete(MON, 1)
local function palettes() local s = "" for i = 1, 16 do s = s .. PC.pal[i] .. " " .. MON.pal[i] .. " " end return s end
local original = palettes()

local SPEAKER = {plays = {}}
function SPEAKER.playAudio(b) SPEAKER.plays[#SPEAKER.plays + 1] = #b return true end
function SPEAKER.stop() SPEAKER.stopped = true end
peripheral = {getNames = function() return {"right", "back"} end,
  hasType = function(n, k) return n == "right" and k == "monitor" or n == "back" and k == "speaker" end,
  wrap = function(n) return n == "right" and MON or SPEAKER end}
package.preload["cc.audio.dfpwm"] = function()
  return {make_decoder = function() return function(s) local t = {} for i = 1, #s * 8 do t[i] = 0 end return t end end}
end

local timers = {}
os.startTimer = function(d) timers[#timers + 1] = d return #timers end
os.cancelTimer = function() end
os.getComputerID = function() return 7 end
settings = {get = function(name) if name == "nexus.lang" then return "pt" end end}
http = {get = function() return nil, "Unknown host" end, request = function() end}

local sent, seq = {}, 0
local function mock()
  nexus_doom = {request = function(path) seq = seq + 1 sent[#sent + 1] = {id = seq, path = path} return seq end}
end
local function take(kind)
  for i, s in ipairs(sent) do
    if s.path:find("/doom/" .. kind, 1, true) == 1 then return table.remove(sent, i) end
  end
end

local function load_() return assert(loadfile("/nexus/doom.lua"))() end
-- runs run() in a coroutine; feed delivers one event (like the game's pullEvent)
local co, result
local function resume(...)
  local r = {coroutine.resume(co, ...)}
  assert(r[1], r[2])
  if coroutine.status(co) == "dead" then result = {done = true, why = r[2], where = r[3]} end
end
local function start(bar)
  sent, result = {}, nil
  co = coroutine.create(function() return load_().run(bar) end)
  resume()
end
local function feed(...) check(not result, "already quit: " .. tostring(result and result.why)) resume(...) end
local function answer(kind, status, body)
  local s = assert(take(kind), "no request " .. kind)
  feed("nexus_doom_response", s.id, status, body)
  return s
end

-- a frame response: by size {palette=, rows={{y,x,text,fg,bg}}}
local PAL = ""
for i = 0, 15 do PAL = PAL .. string.char(i * 16, 255 - i * 16, 7) end
local function frame(sound, blocks, text)
  local s = "1 " .. #sound .. (text and " " .. #text or "") .. "\n" .. sound .. (text or "")
  for _, b in ipairs(blocks) do
    s = s .. (b.palette and "\1" .. (b.palette == true and PAL or b.palette) or "\0") .. string.char(#b.rows)
    for _, r in ipairs(b.rows) do s = s .. string.char(r[1], r[2], #r[3]) .. r[3] .. r[4] .. r[5] end
  end
  return s
end

-- no relay at all: one line
start()
check(result and result.why:find("nexus%-relay") and not result.why:find("\n"), result and result.why)

-- refusal (off, no jar, no WAD): the relay message, in Latin-1, without touching the screen
mock()
start()
answer("open", 403, "Doom desligado no servidor (doom.enabled) \195\160")
check(result and result.why == "Doom desligado no servidor (doom.enabled) \224", result and result.why)
check(palettes() == original and MON.scale == 1, "touched the screen without opening")
start()
answer("open", 404, "nada aqui")
check(result and result.why:find("atualize"), result and result.why)

-- opens on the monitor (scale 0.5) and on the computer, each at its own 4:3 size
start()
answer("open", 200, "0123456789abcdef0123456789abcdef")
check(MON.scale == 0.5, "escala")
local f = assert(take("f"), "no frame request")
check(f.path == "/doom/f?k=0123456789abcdef0123456789abcdef&s=104x52,40x18t&t=&q=1&f=1", f.path)
feed("nexus_doom_response", f.id, 200, frame("", {
  {palette = true, rows = {{0, 0, ("\143"):rep(104), ("1"):rep(104), ("2"):rep(104)}}},
  {palette = true, rows = {{17, 2, "ab", "34", "56"}}},
}, "Vida 75%  Armadura 20%\n"))
check(MON.rows[1][1] == (" "):rep(30) .. ("\143"):rep(104) .. (" "):rep(30), "image in the centre of the monitor")
check(MON.rows[1][2]:sub(31, 134) == ("1"):rep(104) and MON.rows[1][3]:sub(1, 30) == ("f"):rep(30), "colours")
check(PC.rows[18][1]:sub(8, 9) == "ab" and PC.rows[18][2]:sub(8, 9) == "34", "computer: " .. PC.rows[18][1])
-- the small screen: the score as text on the last line, white on black
check(PC.rows[19][1] == "Vida 75%  Armadura 20%" .. (" "):rep(29), PC.rows[19][1])
check(PC.rows[19][2] == ("e"):rep(51) and PC.rows[19][3] == ("f"):rep(51), "score colour")
check(MON.rows[52][1]:find("Vida", 1, true) == nil, "score on the big monitor")
check(MON.pal[1] == 0x00ff07 and PC.pal[2] == 0x10ef07, "palette")
local all = ""
for y = 1, 52 do all = all .. (MON.rows[y] and MON.rows[y][1] or "") end
for _, label in ipairs{"Esc", "Enter", "Usar", "Arma", "<", ">"} do check(all:find(label, 1, true), "no label " .. label) end
-- one frame request at a time, without f=1
f = assert(take("f"))
check(f.path:find("&s=104x52,40x18t&t=&q=%d+$") and not take("f"), f.path)

-- keys: the set goes out at once, with an increasing number; repeats do not count
local function keys_of() local k = take("k") return k and k.path:match("&t=([%d,]*)&q=%d+$") end
feed("key", "w", false)
check(keys_of() == "173", "w")
feed("key", "space", false)
check(keys_of() == "162,173", "espaco")
feed("key", "space", true)
check(keys_of() == nil, "repeat")
feed("key", "up", false) -- another key with the same code
check(keys_of() == nil, "same code")
feed("key_up", "w")
check(keys_of() == nil, "the arrow still held")
feed("key_up", "up")
check(keys_of() == "162", "release")
feed("key_up", "space")
check(keys_of() == "", "none")
for name, code in pairs{a = "160", d = "161", s = "175", left = "172", right = "174", leftCtrl = "163", f = "163", e = "162",
  one = "49", seven = "55", enter = "13", backspace = "27", leftShift = "182", tab = "9", y = "121"} do
  feed("key", name, false)
  check(keys_of() == code, name)
  feed("key_up", name)
  take("k")
end
feed("key", "z", false)
check(keys_of() == nil, "key with no function")

-- touch on the monitor: 3x3 areas; releases by itself after a moment
local function touch(x, y)
  feed("monitor_touch", "right", x, y)
  local code = keys_of()
  feed("timer", #timers)
  check(keys_of() == "", "did not release")
  return code
end
for at, code in pairs{[{5, 5}] = "27", [{80, 5}] = "173", [{160, 5}] = "13", [{5, 26}] = "172", [{80, 26}] = "163",
  [{160, 26}] = "174", [{5, 50}] = "162", [{80, 50}] = "175", [{160, 50}] = "49"} do
  check(touch(at[1], at[2]) == code, "touch " .. at[1] .. "," .. at[2])
end
check(touch(160, 50) == "50", "the next weapon")

-- sound: decoded and played; a frame without rows does not repaint
local before = MON.blits
feed("nexus_doom_response", f.id, 200, frame(("x"):rep(300), {{rows = {}}, {rows = {}}}))
check(SPEAKER.plays[1] == 2400 and MON.blits == before, "som " .. tostring(SPEAKER.plays[1]))

-- the text menu, in the middle of the small screen; the chosen item inverted
feed("timer", -1)
answer("f", 200, frame("", {{rows = {}}, {rows = {}}}, "\n*Novo jogo\n Op\231\245es\n"))
check(PC.rows[9][1]:find("^%s+ Novo jogo %s*$") and PC.rows[10][1]:find(" Op\231\245es", 1, true), PC.rows[9][1] .. "|" .. PC.rows[10][1])
local at = PC.rows[9][1]:find("Novo", 1, true)
check(PC.rows[9][2]:sub(at, at) == "f" and PC.rows[9][3]:sub(at, at) == "e" and PC.rows[10][2]:sub(at, at) == "e", "chosen")
-- menu closed: what the text covered is erased before the new rows
answer("f", 200, frame("", {{rows = {}}, {rows = {}}}, "\n"))
check(not PC.rows[9][1]:find("Novo", 1, true), "menu stayed: " .. PC.rows[9][1])
f = take("f")

-- monitor changed: the reply on the way is for the old drawing; the next one asks for everything
feed("monitor_resize", "right")
feed("nexus_doom_response", f.id, 200, frame("", {{rows = {}}, {rows = {}}}))
f = take("f")
check(f.path:find("&f=1", 1, true), f.path)

-- quit holding Q: a short tap does not quit
feed("key", "q", false)
local short = #timers
feed("key_up", "q")
feed("timer", short)
check(not result, "quit with a short tap")
feed("key", "q", false)
feed("timer", #timers)
check(result and result.why == nil, result and result.why)
check(take("close").path == "/doom/close?k=0123456789abcdef0123456789abcdef", "no close")
check(palettes() == original and MON.scale == 1 and not next(MON.rows) and SPEAKER.stopped, "screen not restored")

-- opened from the browser: its bar on the first line of every screen, the image below it
local function browser()
  start(true)
  answer("open", 200, "ab12")
  return assert(take("f"), "no frame request")
end
f = browser()
check(f.path:find("&s=102x51,38x17t&", 1, true), f.path)
check(MON.rows[1][1]:find("^ < > R Doom +$") and PC.rows[1][1]:find("^ < > R Doom +$"), "no bar: " .. MON.rows[1][1])
feed("nexus_doom_response", f.id, 200, frame("", {
  {palette = true, rows = {{0, 0, ("\143"):rep(102), ("1"):rep(102), ("2"):rep(102)}}},
  {palette = true, rows = {{0, 0, "ab", "34", "56"}}},
}, "\n*Novo jogo\n"))
check(MON.rows[2][1]:find("\143", 1, true) and PC.rows[2][1]:find("ab", 1, true), "image not below the bar")
check(MON.rows[1][1]:find("^ < > R Doom") and PC.rows[1][1]:find("^ < > R Doom"), "the image covered the bar")
-- the game changes the palette: the bar takes its lightest and darkest colours
check(MON.rows[1][2] == ("0"):rep(164) and MON.rows[1][3] == ("f"):rep(164), "bar colours " .. MON.rows[1][2]:sub(1, 1) .. MON.rows[1][3]:sub(1, 1))
answer("f", 200, frame("", {{palette = PAL:reverse(), rows = {}}, {rows = {}}}, "\n"))
check(MON.rows[1][2] == ("f"):rep(164) and MON.rows[1][3] == ("0"):rep(164) and PC.rows[1][2]:sub(1, 1) == "0", "bar colours after the palette changed")
check(PC.rows[1][1]:find("^ < > R Doom"), "closing the menu erased the bar")
-- > does nothing; the rest of the bar never reaches the game
feed("monitor_touch", "right", 5, 1)
check(not result and not take("k"), "> did something")
feed("terminate")
for _, tap in ipairs{{2, "back"}, {7, "reload"}, {40, "address"}} do
  for _, e in ipairs{{"monitor_touch", "right", tap[1], 1}, {"mouse_click", 1, tap[1], 1}} do
    browser()
    feed(unpack(e))
    check(result and result.why == nil and result.where == tap[2], tap[2] .. ": " .. tostring(result and result.where))
    check(take("close") and not take("k") and palettes() == original and MON.scale == 1, "left without closing")
  end
end

-- Ctrl+T
start()
answer("open", 200, "ab12")
feed("terminate")
check(result and result.why == nil and take("close") and palettes() == original and MON.scale == 1, "terminate")

-- the game closed
start()
answer("open", 200, "ab12")
answer("f", 410, "o jogo fechou")
check(result and result.why == "o jogo fechou" and palettes() == original, result and result.why)

-- old relay refuses the size with text
start()
answer("open", 200, "ab12")
answer("f", 400, "pedido inv\195\161lido")
check(result and result.why:find("atualize"), result and result.why)

-- broken frame: no blit off screen, just a message
for _, bad in ipairs{"lixo", "1 0\n\0\1\60\0\2abffff", "1 0\n\0\1\0\0\2ab" .. "zzzz", "1 0\n\0\1\0\0\9ab", "1 9\nx", "1 0 9\nx"} do
  start()
  answer("open", 200, "ab12")
  answer("f", 200, bad)
  check(result and result.why:find("inv\225lida"), bad)
end

-- over HTTP, without the mod: the relay drops and the program gives up
nexus_doom = nil
local reqs = {}
settings = {get = function(name) if name == "nexus.lang" then return "pt" end return "http://relay:1" end}
http.request = function(o) reqs[#reqs + 1] = o.url end
start()
check(reqs[1]:find("^http://relay:1/doom/open%?id=7&n=%d+$"), reqs[1])
local function handle(status, body) return {getResponseCode = function() return status end, readAll = function() return body end, close = function() end} end
feed("http_success", reqs[1], handle(200, "ab12"))
local tries = 0
while not result and tries < 20 do
  tries = tries + 1
  feed("http_failure", reqs[#reqs], "Could not connect")
  if not result then feed("timer", #timers) end
end
check(result and result.why:find("conex") and tries < 10, result and result.why)

io.write("OK\n")
