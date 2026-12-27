-- doom: Doom on the computer and its monitors; the game runs in nexus-relay (nexus-doom.jar)
--   local why, tap = assert(loadfile("/nexus/doom.lua", nil, _ENV))().run(bar)   -- returns on exit (Q held or Ctrl+T); why says why it did not play
--   bar: draws the browser's bar on line 1; tap says what was touched there: "back", "reload" or "address"
local floor, min, max = math.floor, math.min, math.max

-- computer key -> Doom key code (CC does not send Esc: the menu opens with Backspace)
local KEYS = {up = 173, down = 175, left = 172, right = 174, w = 173, s = 175, a = 160, d = 161,
  leftCtrl = 163, rightCtrl = 163, f = 163, space = 162, e = 162, leftShift = 182, rightShift = 182,
  one = 49, two = 50, three = 51, four = 52, five = 53, six = 54, seven = 55,
  enter = 13, numPadEnter = 13, backspace = 27, escape = 27, tab = 9, y = 121, n = 110,
  m = 109} -- toggles the music (the relay does it; the game does not see it)
-- a touch splits the screen in 3x3; the bottom-right corner switches weapon
local AREAS = {27, 173, 13, 172, 163, 174, 162, 175}

local function latin(s)
  return (tostring(s):gsub("\195([\128-\191])", function(c) return string.char(c:byte() + 64) end))
end
local BAD = "bad_relay_response"

local function run(bar)
  local DIR = NEXUS_DIR or "/nexus"
  local i18n = assert(loadfile(DIR .. "/i18n.lua", nil, _ENV))(DIR)
  local t = i18n.t
  local LABELS = {[1] = "Esc", [3] = "Enter", [4] = "<", [6] = ">", [7] = t("doom.button_use"), [9] = t("doom.button_weapon")}
  local paint = assert(loadfile(DIR .. "/screen.lua", nil, _ENV))()
  local tunnel = assert(loadfile(DIR .. "/tunnel.lua", nil, _ENV))()
  local relay = tunnel.find("doom", nexus_doom)
  if not relay then return t("doom.needs_relay") end
  local waiting = {} -- request mark -> kind
  local function ask(kind, path)
    local ok, mark = pcall(relay.send, "/doom/" .. path)
    if ok then waiting[mark] = kind end
    return ok
  end
  local function answer(e)
    local mark, status, body = relay.read(e, waiting)
    if not mark then return end
    local kind = waiting[mark]
    waiting[mark] = nil
    return kind, status, body
  end

  if not ask("open", "open") then return t("net.relay_no_reply") end
  local key
  while not key do
    local kind, status, body = answer({os.pullEvent()})
    if kind == "open" then
      key = status == 200 and body:match("^%x+$")
      if not key then
        if status == 404 then return t("doom.relay_without_doom") end
        return status and body ~= "" and i18n.relay(latin(body)) or t("net.relay_no_reply")
      end
    end
  end

  local views, sizes, saved = {}, {}, {}
  local speakers, queue, decode = {}, {}, nil
  local held, taps, weapon = {}, {}, 0
  local sent, number, layout, asked, full = "", 0, 0, 0, true
  local quit, retry, failures = nil, nil, 0

  -- saves each screen's palette and scale the first time, to restore them on exit
  local function keep(name, t)
    if saved[name] then saved[name].t = t return end
    local s = {t = t, palette = {}, scale = t.getTextScale and t.getTextScale()}
    for i = 0, 15 do s.palette[i] = {t.getPaletteColour(2 ^ i)} end
    saved[name] = s
  end
  local function detect()
    views, speakers = {}, {}
    for _, name in ipairs(peripheral.getNames()) do
      if peripheral.hasType(name, "speaker") then speakers[#speakers + 1] = peripheral.wrap(name) end
      if peripheral.hasType(name, "monitor") then
        local t = peripheral.wrap(name)
        if t.isColour() and #views < 2 then
          keep(name, t)
          t.setTextScale(0.5)
          views[#views + 1] = {t = t, name = name}
        end
      end
    end
    local pc = term.current()
    keep("pc", pc)
    views[#views + 1] = {t = pc}
    if #speakers > 0 and not decode then decode = require("cc.audio.dfpwm").make_decoder() end
  end

  local function write(v, x, y, text, fg, bg)
    v.t.setCursorPos(x, y)
    v.t.blit(text, fg, bg)
  end
  local top = bar and 1 or 0 -- lines above the image
  local function chrome(v)
    if bar then write(v, 1, 1, (" < > R Doom" .. (" "):rep(v.w)):sub(1, v.w), v.light:rep(v.w), v.dark:rep(v.w)) end
  end
  local function blank(v)
    for y = 1 + top, v.h do write(v, 1, y, (" "):rep(v.w), ("0"):rep(v.w), ("f"):rep(v.w)) end
  end
  -- text for the small screen: the score on the last line and the menu in the middle; "e" is the white the relay reserves
  local function say(v, x, y, s, fg, bg) write(v, x, y, s, fg:rep(#s), bg:rep(#s)) end
  local function overlay(v, text)
    local status, menu = text:match("^([^\n]*)\n(.*)$")
    say(v, 1, v.h, (status .. (" "):rep(v.w)):sub(1, v.w), "e", "f")
    local lines, width = {}, 0
    for line in menu:gmatch("([^\n]*)\n") do
      lines[#lines + 1] = line
      width = max(width, min(v.w, #line + 1))
    end
    for i, line in ipairs(lines) do
      local y = max(top, floor((v.h - 1 - #lines) / 2)) + i
      if y < v.h then
        local on = line:sub(1, 1) == "*"
        say(v, floor((v.w - width) / 2) + 1, y, (" " .. line:sub(2) .. (" "):rep(width)):sub(1, width), on and "f" or "e", on and "e" or "f")
      end
    end
  end
  -- the image is 4:3 (pixels are square: width = 2 x height), the rest black with the touch labels
  local function arrange()
    detect()
    sizes = {}
    local seen = {}
    for _, v in ipairs(views) do
      v.w, v.h = v.t.getSize()
      -- small screen (the computer's): the score and menu are unreadable in the image; the relay sends the image without the
      -- score bar (wider: 9:4) and both as text; the last line is kept for the score
      v.small = v.h < 30
      local h, wide = v.h - top - (v.small and 1 or 0), v.small and 2.25 or 2
      local cw, ch = v.w, floor(v.w / wide)
      if ch > h then ch, cw = h, floor(h * wide) end
      cw, ch = max(8, min(164, cw)), max(3, min(81, ch))
      v.ox, v.oy = max(0, floor((v.w - cw) / 2)), top + max(0, floor((h - ch) / 2))
      local name = cw .. "x" .. ch .. (v.small and "t" or "")
      if not seen[name] then
        sizes[#sizes + 1] = {w = cw, h = ch, name = name}
        seen[name] = #sizes
      end
      v.size = seen[name]
      v.t.setCursorBlink(false)
      v.menu, v.light, v.dark = nil, "0", "f"
      chrome(v)
      blank(v)
      if v.name and v.ox >= 7 then
        for at, text in pairs(LABELS) do
          local column, row = (at - 1) % 3, floor((at - 1) / 3)
          local x = column == 0 and 2 or v.w - #text
          write(v, x, floor(v.h * (2 * row + 1) / 6) + 1, text, ("0"):rep(#text), ("f"):rep(#text))
        end
      end
    end
    layout, full = layout + 1, true
  end

  -- the keys pressed now, the same for every request
  local function pressed()
    local codes, list = {}, {}
    for _, set in ipairs{held, taps} do
      for _, code in pairs(set) do
        if not codes[code] then codes[code] = true list[#list + 1] = code end
      end
    end
    table.sort(list)
    return table.concat(list, ",")
  end
  local function changed()
    local now = pressed()
    if now == sent then return end
    sent, number = now, number + 1
    ask("k", ("k?k=%s&t=%s&q=%d"):format(key, now, number))
  end
  local function want()
    local names = {}
    for i, s in ipairs(sizes) do names[i] = s.name end
    sent, number, asked = pressed(), number + 1, layout
    ask("f", ("f?k=%s&s=%s&t=%s&q=%d%s"):format(key, table.concat(names, ","), sent, number, full and "&f=1" or ""))
    full = false
  end

  local function play()
    if #queue > 0 and speakers[1] and speakers[1].playAudio(queue) then
      for i = 2, #speakers do speakers[i].playAudio(queue) end
      queue = {}
    end
  end
  local function hear(sound)
    if #sound == 0 or not speakers[1] then return end
    for _, sample in ipairs(decode(sound)) do queue[#queue + 1] = sample end
    -- the speaker fell behind: keep only the newest 0.3 s
    if #queue > 14400 then
      local tail = {}
      for i = #queue - 14399, #queue do tail[#tail + 1] = queue[i] end
      queue = tail
    end
    play()
  end

  -- a frame: "seq sound [text]\n", the sound, the text and, per size, the palette (if changed) and the changed lines
  local function draw(body)
    local length, extra, p = body:match("^%d+ (%d+) ?(%d*)\n()")
    assert(p, BAD)
    local sound = body:sub(p, p + length - 1)
    assert(#sound == tonumber(length), BAD)
    p = p + length
    local text
    if extra ~= "" then
      text = body:sub(p, p + extra - 1)
      assert(#text == tonumber(extra) and text:find("^[^\n]*\n"), BAD)
      p = p + extra
      -- the menu changed: clear the old text (the relay resends the image it covered)
      for _, v in ipairs(views) do
        local menu = text:match("\n(.*)$")
        if v.small and v.menu ~= menu then
          if v.menu then blank(v) end
          v.menu = menu
        end
      end
    end
    local ok
    ok, p = pcall(paint, body, p, sizes, function(i, rgb)
      local light, dark, most, least = nil, nil, -1, 1e9
      for c = 0, 15 do
        local r, g, b = rgb:byte(c * 3 + 1, c * 3 + 3)
        local lum = 0.3 * r + 0.59 * g + 0.11 * b
        if lum > most then light, most = ("%x"):format(c), lum end
        if lum < least then dark, least = ("%x"):format(c), lum end
        for _, v in ipairs(views) do
          if v.size == i then v.t.setPaletteColour(2 ^ c, r * 65536 + g * 256 + b) end
        end
      end
      for _, v in ipairs(views) do
        if v.size == i and (v.light ~= light or v.dark ~= dark) then
          v.light, v.dark = light, dark
          chrome(v)
        end
      end
    end, function(i, x, y, text, fg, bg)
      for _, v in ipairs(views) do
        if v.size == i then write(v, v.ox + x + 1, v.oy + y + 1, text, fg, bg) end
      end
    end)
    assert(ok and p == #body + 1, BAD)
    if text then
      for _, v in ipairs(views) do
        if v.small then overlay(v, text) end
      end
    end
    hear(sound)
  end

  local function touch(v, x, y)
    if bar and y == 1 then return x <= 3 and "back" or x > 7 and "address" or x > 5 and "reload" or nil end
    local at = min(2, floor((y - 1) * 3 / v.h)) * 3 + min(2, floor((x - 1) * 3 / v.w)) + 1
    local code = AREAS[at]
    if not code then
      weapon = weapon % 7 + 1
      code = 48 + weapon
    end
    taps[os.startTimer(0.2)] = code
    changed()
  end

  local codes = {}
  for name, code in pairs(KEYS) do
    if keys[name] then codes[keys[name]] = code end
  end

  local function loop()
    arrange()
    want()
    while true do
      local e = {os.pullEvent()}
      local kind, status, body = answer(e)
      local event = e[1]
      if kind == "f" then
        if status == 200 then
          failures = 0
          -- frame asked before the screen changed size: drop it and ask for everything
          if asked == layout then draw(body) end
          want()
        elseif status == 400 then
          return t("doom.relay_outdated")
        elseif status == 404 or status == 410 then
          return t("relay.doom_game_closed")
        else
          failures, full = failures + 1, true
          if failures == 5 then return t("doom.lost_connection") end
          retry = os.startTimer(1)
        end
      elseif event == "key" and not e[3] then
        if e[2] == keys.q then
          quit = os.startTimer(1)
        elseif codes[e[2]] then
          held[e[2]] = codes[e[2]]
          changed()
        end
      elseif event == "key_up" then
        if e[2] == keys.q then quit = nil end
        held[e[2]] = nil
        changed()
      elseif event == "timer" then
        if e[2] == quit then return end
        if e[2] == retry then
          want()
        elseif taps[e[2]] then
          taps[e[2]] = nil
          changed()
        end
      elseif event == "monitor_touch" then
        for _, v in ipairs(views) do
          if v.name == e[2] then
            local tap = touch(v, e[3], e[4])
            if tap then return nil, tap end
            break
          end
        end
      elseif event == "mouse_click" then
        local tap = touch(views[#views], e[3], e[4])
        if tap then return nil, tap end
      elseif event == "speaker_audio_empty" then
        play()
      elseif event == "monitor_resize" or event == "peripheral" or event == "peripheral_detach" or event == "term_resize" then
        arrange()
      end
    end
  end

  local ok, why, tap = pcall(loop)
  ask("close", "close?k=" .. key)
  for _, s in ipairs(speakers) do pcall(s.stop) end
  for _, s in pairs(saved) do
    -- a monitor may have been removed
    pcall(function()
      local t = s.t
      for i = 0, 15 do t.setPaletteColour(2 ^ i, table.unpack(s.palette[i])) end
      if s.scale then t.setTextScale(s.scale) end
      t.setBackgroundColor(colors.black)
      t.setTextColor(colors.white)
      t.clear()
      t.setCursorPos(1, 1)
    end)
  end
  if ok then return why, tap end
  why = tostring(why)
  if why:find("Terminated", 1, true) then return end
  if why:find(BAD, 1, true) then return t("net.bad_relay_reply") end
  error(why, 0)
end

return {run = run}
