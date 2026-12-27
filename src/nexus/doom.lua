-- doom: o Doom no computador e nos monitores; o jogo roda no nexus-relay (nexus-doom.jar)
--   local aviso = assert(loadfile("/nexus/doom.lua", nil, _ENV))().run()   -- volta ao sair (Q segurado ou Ctrl+T); aviso: por que não jogou
local floor, min, max = math.floor, math.min, math.max

-- tecla do computador -> código do Doom (o CC não entrega o Esc: o menu abre com Backspace)
local KEYS = {up = 173, down = 175, left = 172, right = 174, w = 173, s = 175, a = 160, d = 161,
  leftCtrl = 163, rightCtrl = 163, f = 163, space = 162, e = 162, leftShift = 182, rightShift = 182,
  one = 49, two = 50, three = 51, four = 52, five = 53, six = 54, seven = 55,
  enter = 13, numPadEnter = 13, backspace = 27, escape = 27, tab = 9, y = 121, n = 110,
  m = 109} -- liga e desliga a música (o relay faz; o jogo não vê)
-- o toque divide a tela em 3x3; o canto de baixo à direita troca de arma
local AREAS = {27, 173, 13, 172, 163, 174, 162, 175}
local LABELS = {[1] = "Esc", [3] = "Enter", [4] = "<", [6] = ">", [7] = "Usar", [9] = "Arma"}

local function latin(s)
  return (tostring(s):gsub("\195([\128-\191])", function(c) return string.char(c:byte() + 64) end))
end
local BAD = "resposta inválida do relay"

local function run()
  local tunnel = assert(loadfile("/nexus/tunnel.lua", nil, _ENV))()
  local relay = tunnel.find("doom", nexus_doom)
  if not relay then return "Doom precisa do nexus-relay.jar (no servidor ou em nexus.tv)" end
  local waiting = {} -- marca do pedido -> tipo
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

  if not ask("open", "open") then return "o relay não respondeu" end
  local key
  while not key do
    local kind, status, body = answer({os.pullEvent()})
    if kind == "open" then
      key = status == 200 and body:match("^%x+$")
      if not key then
        if status == 404 then return "este relay não tem o Doom: atualize o nexus-relay.jar" end
        return status and body ~= "" and latin(body) or "o relay não respondeu"
      end
    end
  end

  local views, sizes, saved = {}, {}, {}
  local speakers, queue, decode = {}, {}, nil
  local held, taps, weapon = {}, {}, 0
  local sent, number, layout, asked, full = "", 0, 0, 0, true
  local quit, retry, failures = nil, nil, 0

  -- guarda paleta e escala de cada tela na primeira vez, para devolver na saída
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
  local function blank(v)
    for y = 1, v.h do write(v, 1, y, (" "):rep(v.w), ("0"):rep(v.w), ("f"):rep(v.w)) end
  end
  -- o texto da tela pequena: o placar na última linha e o menu no meio; "e" é o branco que o relay reserva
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
      local y = max(0, floor((v.h - 1 - #lines) / 2)) + i
      if y < v.h then
        local on = line:sub(1, 1) == "*"
        say(v, floor((v.w - width) / 2) + 1, y, (" " .. line:sub(2) .. (" "):rep(width)):sub(1, width), on and "f" or "e", on and "e" or "f")
      end
    end
  end
  -- a imagem em 4:3 (os pontos são quadrados: largura = 2 x altura), o resto preto com os rótulos do toque
  local function arrange()
    detect()
    sizes = {}
    local seen = {}
    for _, v in ipairs(views) do
      v.w, v.h = v.t.getSize()
      -- tela pequena (a do computador): placar e menu não se leem na imagem. O relay manda a imagem sem a
      -- barra do placar (mais larga: 9:4) e os dois em texto, e a última linha fica para o placar
      v.small = v.h < 30
      local h, wide = v.small and v.h - 1 or v.h, v.small and 2.25 or 2
      local cw, ch = v.w, floor(v.w / wide)
      if ch > h then ch, cw = h, floor(h * wide) end
      cw, ch = max(8, min(164, cw)), max(3, min(81, ch))
      v.ox, v.oy = max(0, floor((v.w - cw) / 2)), max(0, floor((h - ch) / 2))
      local name = cw .. "x" .. ch .. (v.small and "t" or "")
      if not seen[name] then
        sizes[#sizes + 1] = {w = cw, h = ch, name = name}
        seen[name] = #sizes
      end
      v.size = seen[name]
      v.t.setCursorBlink(false)
      v.menu = nil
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

  -- o conjunto das teclas apertadas agora, igual em qualquer pedido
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
    -- o alto-falante atrasou: fica só o mais novo (0,3 s)
    if #queue > 14400 then
      local tail = {}
      for i = #queue - 14399, #queue do tail[#tail + 1] = queue[i] end
      queue = tail
    end
    play()
  end

  -- um quadro: "seq som [texto]\n", o som, o texto e, por tamanho, a paleta (se mudou) e as linhas que mudaram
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
      -- o menu mudou: apaga o texto antigo (o relay manda de novo a imagem que ele cobria)
      for _, v in ipairs(views) do
        local menu = text:match("\n(.*)$")
        if v.small and v.menu ~= menu then
          if v.menu then blank(v) end
          v.menu = menu
        end
      end
    end
    for i, size in ipairs(sizes) do
      local flag = body:byte(p)
      assert(flag == 0 or flag == 1, BAD)
      p = p + 1
      if flag == 1 then
        assert(#body >= p + 47, BAD)
        for c = 0, 15 do
          local r, g, b = body:byte(p + c * 3, p + c * 3 + 2)
          for _, v in ipairs(views) do
            if v.size == i then v.t.setPaletteColour(2 ^ c, r * 65536 + g * 256 + b) end
          end
        end
        p = p + 48
      end
      local rows = body:byte(p)
      assert(rows, BAD)
      p = p + 1
      for _ = 1, rows do
        local y, x, n = body:byte(p, p + 2)
        assert(n and n > 0 and y < size.h and x + n <= size.w and #body >= p + 2 + 3 * n, BAD)
        local text = body:sub(p + 3, p + 2 + n)
        local fg, bg = body:sub(p + 3 + n, p + 2 + 2 * n), body:sub(p + 3 + 2 * n, p + 2 + 3 * n)
        assert(not fg:find("[^0-9a-f]") and not bg:find("[^0-9a-f]"), BAD)
        for _, v in ipairs(views) do
          if v.size == i then write(v, v.ox + x + 1, v.oy + y + 1, text, fg, bg) end
        end
        p = p + 3 + 3 * n
      end
    end
    assert(p == #body + 1, BAD)
    if text then
      for _, v in ipairs(views) do
        if v.small then overlay(v, text) end
      end
    end
    hear(sound)
  end

  local function touch(v, x, y)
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
          -- desenho pedido antes de a tela mudar de tamanho: descarta e pede tudo
          if asked == layout then draw(body) end
          want()
        elseif status == 400 then
          return "o Doom do relay \233 antigo: atualize o nexus-relay.jar e o nexus-doom.jar"
        elseif status == 404 or status == 410 then
          return "o jogo fechou"
        else
          failures, full = failures + 1, true
          if failures == 5 then return "perdi a conexão com o relay" end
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
          if v.name == e[2] then touch(v, e[3], e[4]) break end
        end
      elseif event == "mouse_click" then
        touch(views[#views], e[3], e[4])
      elseif event == "speaker_audio_empty" then
        play()
      elseif event == "monitor_resize" or event == "peripheral" or event == "peripheral_detach" or event == "term_resize" then
        arrange()
      end
    end
  end

  local ok, why = pcall(loop)
  ask("close", "close?k=" .. key)
  for _, s in ipairs(speakers) do pcall(s.stop) end
  for _, s in pairs(saved) do
    -- um monitor pode ter sido retirado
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
  if ok then return why end
  why = tostring(why)
  if why:find("Terminated", 1, true) then return end
  if why:find(BAD, 1, true) then return BAD end
  error(why, 0)
end

return {run = run}
