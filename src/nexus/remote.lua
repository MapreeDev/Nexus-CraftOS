-- remote: the central of the fleet opens the terminal of a device, or gives it a name, over rednet (nexus ssh).
-- Anyone with a modem can send or read rednet, so nothing here trusts it: the central has a code, typed once on
-- each device (nexus join), and every message is encrypted and signed with a key made from it (auth.lua)
local _, t = ...
local env = _ENV or getfenv()
local DIR = env.NEXUS_DIR or "/nexus"
local S = assert(loadfile(DIR .. "/speakers.lua", nil, env))(nil, t) -- modems and names
local M = {PROTO = "nexus-remote"}
local LETTERS = "23456789abcdefghjkmnpqrstuvwxyz" -- none that looks like another
local BEAT, SILENT, FRAME, MAXW, MAXH = 5, 20, 0.1, 162, 60 -- s; s without a word: gone; s between two drawings
local INPUT = {char = true, key = true, key_up = true, paste = true, mouse_click = true, mouse_up = true, mouse_drag = true, mouse_scroll = true, terminate = true}
local floor = math.floor

local lib
local function auth()
  if not lib then
    if not fs.exists(DIR .. "/auth.lua") then
      local got, why = assert(loadfile(DIR .. "/get.lua", nil, env))().need("auth", function() end)
      if got ~= true then error(why or t("web.nexus_updated"), 0) end
    end
    lib = assert(loadfile(DIR .. "/auth.lua", nil, env))()
  end
  return lib
end

-- ===== keys =====
local pool = ""
local function random()
  local parts = {pool, tostring({}), os.epoch("utc"), os.clock(), os.getComputerID()}
  for _ = 1, 16 do parts[#parts + 1] = math.random(0, 2147483646) end
  pool = auth().sha256(table.concat(parts, "|"))
  return auth().hex(auth().sha256("out" .. pool))
end
-- the code of the central, made once; about 59 bits
function M.code(make)
  local code = settings.get("nexus.fleet_code")
  if type(code) == "string" or not make then return code end
  code = ""
  for pair in random():sub(1, 24):gmatch("..") do
    local n = tonumber(pair, 16) % #LETTERS + 1
    code = code .. (#code % 5 == 4 and "-" or "") .. LETTERS:sub(n, n)
  end
  settings.set("nexus.fleet_code", code)
  settings.save()
  return code
end
-- a device keeps only its own key: it does not open the others
function M.key(code, id) return auth().hmac((code:lower():gsub("%W", "")), "pc" .. ("%.0f"):format(id)) end

-- ===== messages: a list of strings, numbers and booleans =====
local function pack(list)
  local out = {}
  for i, v in ipairs(list) do
    local s = tostring(v)
    out[i] = type(v):sub(1, 1) .. #s .. ":" .. s
  end
  return table.concat(out)
end
local function unpackList(s)
  local out, at = {}, 1
  while at <= #s do
    local kind, len, from = s:match("^(%a)(%d+):()", at)
    if not kind then return {} end
    local v = s:sub(from, from + len - 1)
    if kind == "n" then v = tonumber(v) elseif kind == "b" then v = v == "true" end
    out[#out + 1], at = v, from + len
  end
  return out
end
-- a conversation; a and b are random, one from each side, so an old one cannot be repeated
local function session(key, me, peer, a, b)
  local k, sent, got = auth().hmac(key, "session" .. a .. b), 0, 0
  local secret = auth().sha256(k .. "secret")
  local function cipher(from, n, s)
    local out = {}
    for i = 1, #s, 32 do
      local pad = auth().sha256(secret .. from .. ":" .. n .. ":" .. i) -- one block of SHA-256
      local piece = {s:byte(i, i + 31)}
      for j = 1, #piece do piece[j] = bit32.bxor(piece[j], pad:byte(j)) end
      out[#out + 1] = string.char((table.unpack or unpack)(piece))
    end
    return table.concat(out)
  end
  local C = {}
  function C.send(...)
    sent = sent + 1
    local m = {n = sent, c = cipher(me, sent, pack({...}))}
    m.mac = auth().seal(k, me, peer, m)
    m.v, m.t = 1, "d"
    rednet.send(peer, m, M.PROTO)
  end
  function C.read(m)
    if type(m.n) ~= "number" or m.n <= got or m.n % 1 ~= 0 or type(m.c) ~= "string" or type(m.mac) ~= "string" then return end
    if auth().seal(k, peer, me, {n = m.n, c = m.c}) ~= m.mac then return end
    got = m.n
    return unpackList(cipher(peer, m.n, m.c))
  end
  return C
end
local function heard(e)
  local m = e[1] == "rednet_message" and e[4] == M.PROTO and e[3]
  return type(m) == "table" and m.v == 1 and m or nil
end
local function nonce(v) return type(v) == "string" and #v == 64 end

-- ===== the device: runs beside its programs (fleet.lua) =====
local function screen(w, h)
  local win = window.create(term.current(), 1, 1, w, h, false)
  local last, L = {}, {win = win}
  function L.changes()
    local x, y = win.getCursorPos()
    local out, colors_ = {"s", x, y, win.getCursorBlink(), win.getTextColor()}, {}
    for i = 0, 15 do
      local r, g, b = win.getPaletteColour(2 ^ i)
      colors_[#colors_ + 1] = ("%02x%02x%02x"):format(floor(r * 255 + 0.5), floor(g * 255 + 0.5), floor(b * 255 + 0.5))
    end
    out[6] = table.concat(colors_)
    local state = pack(out)
    for line = 1, h do
      local text, fg, bg = win.getLine(line)
      local all = text .. fg .. bg
      if last[line] ~= all then
        last[line] = all
        out[#out + 1], out[#out + 2], out[#out + 3], out[#out + 4] = line, text, fg, bg
      end
    end
    if #out == 6 and state == last.state then return nil end
    last.state = state
    return out
  end
  return L
end

function M.serve(shell)
  local me, conf = os.getComputerID(), settings.get("nexus.fleet")
  if type(conf) ~= "table" then return end
  local central, key = conf.central, conf.key
  local lead = central == me
  if lead then M.code(true) elseif type(key) ~= "string" then return end
  local waiting, live, co, want, target, view, last -- live: the conversation; co: the program on the remote screen
  local frame, stale
  local beat = os.startTimer(BEAT)
  local function drop() live, co, view = nil, nil, nil end
  local function resume(...)
    if not co or want and want ~= ... and ... ~= "terminate" then return end
    local before = term.redirect(target)
    local ok, filter = coroutine.resume(co, ...)
    target = term.redirect(before)
    want = ok and filter or nil
    frame = frame or os.startTimer(FRAME)
    if coroutine.status(co) == "dead" then
      live.send("bye")
      drop()
    end
  end
  local function act(c)
    last = os.epoch("utc")
    local what = c[1]
    if what == "start" and type(c[2]) == "number" and type(c[3]) == "number" then
      view = screen(math.max(1, math.min(MAXW, floor(c[2]))), math.max(1, math.min(MAXH, floor(c[3]))))
      target, want = view.win, nil
      co = coroutine.create(function() os.run({shell = shell}, "/rom/programs/shell.lua") end)
      resume()
    elseif what == "e" and INPUT[c[2]] then resume((table.unpack or unpack)(c, 2))
    elseif what == "name" and type(c[2]) == "string" then
      local name = S.clean(c[2])
      os.setComputerLabel(name ~= "" and name or nil)
      os.queueEvent("nexus_named")
      live.send("named", name)
      if not co then drop() end
    elseif what == "ping" then live.send("pong")
    elseif what == "bye" then drop() end
  end
  while true do
    local e = {os.pullEventRaw()}
    local m = heard(e)
    if m then
      if lead and m.t == "check" and nonce(m.a) then
        -- a device asks whether the code typed there is right
        local k = M.key(M.code(true), e[2])
        if m.mac == auth().hmac(k, "check" .. m.a) then rednet.send(e[2], {v = 1, t = "checked", mac = auth().hmac(k, "checked" .. m.a)}, M.PROTO)
        else rednet.send(e[2], {v = 1, t = "wrong"}, M.PROTO) end
      elseif not lead and e[2] == central then
        if m.t == "open" and nonce(m.a) then
          local b = random()
          waiting = session(key, me, central, m.a, b)
          rednet.send(central, {v = 1, t = "hi", b = b, mac = auth().hmac(key, "hi" .. m.a .. b)}, M.PROTO)
        elseif m.t == "d" then
          local c = live and live.read(m)
          if not c and waiting then
            c = waiting.read(m)
            if c then drop() live, waiting = waiting, nil end -- only now it is known to be the central
          end
          if c then act(c) end
        end
      end
    elseif e[1] == "timer" and e[2] == frame then
      frame = nil
      local out = view and view.changes()
      if out then live.send((table.unpack or unpack)(out)) end
    elseif e[1] == "timer" and e[2] == beat then
      beat = os.startTimer(BEAT)
      if live and os.epoch("utc") - last > SILENT * 1000 then drop() end
    elseif e[1] == "nexus_updated" then stale = true
    elseif not INPUT[e[1]] then resume((table.unpack or unpack)(e, 1, 8)) end
    if stale and not co then return "reload" end
  end
end

-- nexus join: is the code the one of the central? The key, or nil and the reason
function M.pair(central, code)
  local key, a = M.key(code, os.getComputerID()), random()
  rednet.send(central, {v = 1, t = "check", a = a, mac = auth().hmac(key, "check" .. a)}, M.PROTO)
  local timer = os.startTimer(3)
  while true do
    local e = {os.pullEvent()}
    local m = heard(e)
    if e[1] == "timer" and e[2] == timer then return nil, t("remote.no_check") end
    if m and e[2] == central then
      if m.t == "checked" and m.mac == auth().hmac(key, "checked" .. a) then return key end
      if m.t == "wrong" then return nil, t("remote.wrong_code") end
    end
  end
end

-- ===== the central =====
local function connect(id)
  if not S.open() then return nil, t("fleet.needs_modem") end
  local code = M.code()
  if not code then return nil, t("remote.restart") end
  local key, a, me = M.key(code, id), random(), os.getComputerID()
  rednet.send(id, {v = 1, t = "open", a = a}, M.PROTO)
  local timer = os.startTimer(3)
  while true do
    local e = {os.pullEvent()}
    local m = heard(e)
    if e[1] == "timer" and e[2] == timer then return nil, t("remote.no_answer") end
    if m and e[2] == id and m.t == "hi" and nonce(m.b) and m.mac == auth().hmac(key, "hi" .. a .. m.b) then return session(key, me, id, a, m.b) end
  end
end

function M.rename(id, name)
  name = S.clean(name)
  if id == os.getComputerID() then
    os.setComputerLabel(name ~= "" and name or nil)
    os.queueEvent("nexus_named")
    return true
  end
  local C, why = connect(id)
  if not C then return nil, why end
  C.send("name", name)
  local timer = os.startTimer(3)
  while true do
    local e = {os.pullEvent()}
    local m = heard(e)
    if e[1] == "timer" and e[2] == timer then return nil, t("remote.no_answer") end
    local c = m and e[2] == id and C.read(m)
    if c and c[1] == "named" then return true end
  end
end

-- the terminal of the device on this screen, until exit there or F10 here
function M.open(id, name)
  local C, why = connect(id)
  if not C then return nil, why end
  local w, h = term.getSize()
  local bar = (" " .. (name ~= "" and name .. " " or "") .. "pc" .. ("%.0f"):format(id)):sub(1, math.max(0, w - 10))
  bar = bar .. (" "):rep(w - 9 - #bar) .. " F10 [x] "
  local function footer()
    term.setCursorPos(1, h)
    term.blit(bar:sub(-w), ("0"):rep(math.min(w, #bar)), ("7"):rep(math.min(w, #bar)))
  end
  term.setBackgroundColor(colors.black)
  term.clear()
  footer()
  C.send("start", w, h - 1)
  local function draw(c)
    term.setCursorBlink(false)
    for i = 0, 15 do term.setPaletteColour(2 ^ i, tonumber(c[6]:sub(i * 6 + 1, i * 6 + 6), 16)) end
    for i = 7, #c, 4 do
      term.setCursorPos(1, c[i])
      term.blit(c[i + 1], c[i + 2], c[i + 3])
    end
    footer()
    term.setTextColor(c[5])
    term.setCursorPos(c[2], c[3])
    term.setCursorBlink(c[4] and c[3] >= 1 and c[3] < h)
  end
  local beat, last, reason = os.startTimer(BEAT), os.epoch("utc"), nil
  while true do
    local e = {os.pullEventRaw()}
    local m = heard(e)
    local c = m and e[2] == id and C.read(m)
    if c then
      last = os.epoch("utc")
      if c[1] == "s" then draw(c) elseif c[1] == "bye" then break end
    elseif e[1] == "timer" and e[2] == beat then
      if os.epoch("utc") - last > SILENT * 1000 then reason = t("remote.lost") break end
      beat = os.startTimer(BEAT)
      C.send("ping")
    elseif e[1] == "key" and e[2] == keys.f10 or e[1] == "mouse_click" and e[4] == h then
      if e[1] == "key" or e[3] > w - 5 then C.send("bye") break end
    elseif INPUT[e[1]] and not (e[1]:find("^mouse") and e[4] >= h) then C.send("e", (table.unpack or unpack)(e)) end
  end
  for i = 0, 15 do term.setPaletteColour(2 ^ i, term.nativePaletteColour(2 ^ i)) end
  term.setBackgroundColor(colors.black)
  term.setTextColor(colors.white)
  term.setCursorBlink(false)
  term.clear()
  term.setCursorPos(1, 1)
  return not reason or nil, reason
end

-- number or name of a device -> number, name; without one, shows the list and asks
function M.find(who)
  local saved, list = settings.get("nexus.fleet_pcs"), {}
  for _, p in ipairs(type(saved) == "table" and saved or {}) do
    if type(p) == "table" and type(p.id) == "number" and p.id ~= os.getComputerID() then list[#list + 1] = {id = p.id, name = S.clean(p.name)} end
  end
  table.sort(list, function(a, b) return a.id < b.id end)
  if not who then
    for _, p in ipairs(list) do print(("%.0f  %s"):format(p.id, p.name)) end
    write(t("remote.which") .. " ")
    who = env.read()
  end
  for _, p in ipairs(list) do if p.id == tonumber(who) then return p.id, p.name end end
  local found
  for _, p in ipairs(list) do
    if p.name:lower() == who:lower() then
      if found then return nil, t("remote.same_name", {name = who}) end
      found = p
    end
  end
  if found then return found.id, found.name end
  return nil, t("remote.unknown", {name = who})
end

return M
