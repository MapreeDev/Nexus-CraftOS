-- tv: player de video do Nexus; o relay (nexus-relay.jar) converte o YouTube em quadros e DFPWM
local floor, max, min = math.floor, math.max, math.min
local HALF = 48000 -- amostras por parte de som (1 s)
local PADRAO = "http://craft-tv:8791"
local RELEASE = "https://github.com/MapreeDev/Nexus-CraftOS/releases/latest"

-- um relay tem request(caminho[, corpo]) e read(evento) -> caminho, status, corpo (sem status: falhou)
local function web(base)
  return {
    request = function(path, body) http.request({url = base .. path, body = body, binary = true, timeout = 60}) end,
    read = function(e)
      if (e[1] ~= "http_success" and e[1] ~= "http_failure") or e[2]:find(base, 1, true) ~= 1 then return end
      local path, r = e[2]:sub(#base + 1), e[1] == "http_success" and e[3] or e[4]
      if not r then return path, nil, tostring(e[3]) end
      local status, body = r.getResponseCode(), r.readAll() or ""
      r.close()
      return path, status, body
    end,
  }
end
-- o mod no servidor: global nexus_relay, sem rede
local function mod(api)
  local asked, refused = {}, 0
  return {
    request = function(path, body)
      local ok, id = pcall(api.request, path, body)
      if not ok then
        refused = refused - 1
        os.queueEvent("nexus_relay_response", refused, 503, tostring(id))
        id = refused
      end
      asked[id] = path
    end,
    read = function(e)
      local path = e[1] == "nexus_relay_response" and asked[e[2]]
      if not path then return end
      asked[e[2]] = nil
      return path, e[3], e[4]
    end,
  }
end
-- o mod; senao nexus.tv, se configurado; senao o endereco padrao, se responder; senao nada
local function find()
  if nexus_relay then return mod(nexus_relay) end
  local url = settings.get("nexus.tv")
  if url then return web(url) end
  local r = http.get({url = PADRAO .. "/ok", timeout = 3})
  if r then r.close() return web(PADRAO) end
end
-- pedido que espera a resposta: status, corpo
local function get(relay, path)
  relay.request(path)
  while true do
    local p, status, body = relay.read({os.pullEvent()})
    if p == path then return status, body end
  end
end
-- o relay para um video do disco: no primeiro /open manda os bytes em pedacos, e o /open vira o do envio.
-- O resto passa direto: quem toca não sabe a diferenca
local PIECE = 65536
local function upload(relay, data, title)
  local id, at, sending, asked, opened, again = nil, 0, nil, nil, nil, true
  local function send()
    if not id then sending = "/up?size=" .. #data relay.request(sending)
    elseif at < #data then sending = "/up/" .. id .. "?at=" .. at relay.request(sending, data:sub(at + 1, at + PIECE))
    else
      sending, opened = nil, (asked:gsub("^/open%?.-&s=", "/open?f=" .. id .. "&s=", 1))
      relay.request(opened)
    end
  end
  return {
    request = function(path)
      if path:sub(1, 6) ~= "/open?" then return relay.request(path) end
      asked = path
      if not sending then send() end
    end,
    read = function(e)
      local path, status, body = relay.read(e)
      if not path then return end
      if path == sending then
        if status == 200 then
          if id then at = at + PIECE else id = body:match("^%x+") end
          return send()
        end
        sending = nil
        -- UTF-8, como o que vem do relay
        if status == 404 and not id then body = "O relay n\195\163o aceita v\195\173deo do disco: atualize o nexus-relay.jar" end
        return asked, status, body
      end
      if path ~= opened then return path, status, body end
      opened = nil
      -- o relay ja tinha jogado o envio fora: manda de novo, uma vez
      if status == 404 and again then
        id, at, again = nil, 0, false
        return send()
      end
      if status == 200 then again, body = true, body:match("^[^\n]*\n") .. title end
      return asked, status, body
    end,
  }
end
-- pagina para quando nao ha relay; com id, mostra a capa e o titulo do video
local function missing(id, fetch)
  local notice = '<p>Sem v\237deo: falta o nexus-relay.jar. <a href="' .. RELEASE .. '">Baixar</a></p>'
  local video = ""
  if id then
    local body = fetch("https://www.youtube.com/oembed?format=json&url=https://youtu.be/" .. id)
    local ok, info = pcall(textutils.unserialiseJSON, body or "")
    local title = ok and type(info) == "table" and info.title or "V\237deo do YouTube"
    video = "<h3>" .. title:gsub("&", "&amp;"):gsub("<", "&lt;") .. "</h3>" ..
      '<img src="https://i.ytimg.com/vi/' .. id .. '/hqdefault.jpg" alt="">'
  end
  return '<title>YouTube</title><style>body{margin:0;background:#0f0f0f;color:#f1f1f1}img{width:100%}h3,p{margin:8px 16px}a{color:#ff9233}</style>' ..
    notice .. video
end

local volume = 1 -- 0 a 3, como o speaker.playAudio; vale ate fechar o navegador
-- tocar{relay=, id=video (ou query="u=...&r=..."), t=segundo, views=fn, detect=fn, decode=fn}
-- volta quando o jogador sai, com o motivo se o video nao tocou
local function play(o)
  local views, spk = o.views(), {}
  for _, n in ipairs(peripheral.getNames()) do
    if peripheral.hasType(n, "speaker") then spk[#spk + 1] = {p = peripheral.wrap(n), at = 0} end
  end
  local sizes, list, sizeOf, shown, bars
  local function layout()
    views = o.views()
    list, sizes, sizeOf, shown, bars = {}, {}, {}, {}, {}
    local seen = {}
    for _, v in ipairs(views) do
      local k = v.w .. "x" .. (v.h - 2)
      if not seen[k] and #list < 3 then list[#list + 1] = k sizes[#list] = {v.w, v.h - 2} seen[k] = #list end
      sizeOf[v] = seen[k]
    end
  end
  local sid, openPath, title, dur, secs = nil, nil, "", 0, 2
  local base, pos, t0 = o.t or 0, 0, nil -- inicio da sessao no video, posicao nela, ancora do relogio
  local paused, ended, err = false, false, nil
  local live -- transmissao: sem duracao nem avanco, sempre na borda
  local chunks, fly, nfly, nxt, ndec, dec, lastk = {}, {}, 0, 0, 0, nil, nil

  local ask = o.relay.request
  local function hush() for _, s in ipairs(spk) do s.p.stop() end end
  local function now() return t0 and (os.epoch("utc") - t0) / 1000 or pos end
  local function stop() pos = now() t0 = nil hush() end
  local function close() if sid then ask("/close/" .. sid) sid = nil end end

  local function msg(text)
    for _, v in ipairs(views) do
      local y = floor(v.h / 2)
      local row = 0
      for i = 1, #text, v.w do
        local s = text:sub(i, i + v.w - 1)
        s = (" "):rep(floor((v.w - #s) / 2)) .. s
        s = s .. (" "):rep(v.w - #s)
        v.t.setCursorPos(1, y + row)
        v.t.blit(s, ("0"):rep(v.w), ("f"):rep(v.w))
        row = row + 1
      end
      shown[v] = nil
    end
  end
  local function open(at)
    stop() close()
    base, pos = live and 0 or floor(max(0, at)), 0
    chunks, fly, nfly, nxt, ndec, lastk = {}, {}, 0, 0, 0, nil
    ended, err = false, nil
    dec = #spk > 0 and require("cc.audio.dfpwm").make_decoder()
    openPath = "/open?" .. (o.query or "v=" .. o.id) .. "&s=" .. table.concat(list, ",") .. "&t=" .. base
    msg("carregando...")
    ask(openPath)
  end
  local function seek(d)
    if live then return end
    open(min(base + now() + d, max(0, dur - 2)))
  end

  local function parse(s)
    local nl = s:find("\n", 1, true)
    local n = {}
    for x in s:sub(1, nl - 1):gmatch("%d+") do n[#n + 1] = tonumber(x) end
    local c = {data = s, n = n[1], fps = n[2], grp = n[3], al = n[4], a = nl + 1, v = {}}
    local p = nl + 1 + c.al
    for i = 1, #sizes do c.v[i] = p p = p + n[4 + i] end
    return c
  end
  -- o decodificador tem estado: decodifica os pedacos em ordem
  local function decode()
    while #spk > 0 and chunks[ndec] do
      local c = chunks[ndec]
      c.pcm = {}
      for i = 0, c.al - 1, HALF / 8 do
        c.pcm[#c.pcm + 1] = dec(c.data:sub(c.a + i, c.a + min(c.al, i + HALF / 8) - 1))
      end
      ndec = ndec + 1
    end
  end
  local function feed()
    if not t0 then return end
    local span = secs * HALF
    for _, s in ipairs(spk) do
      if s.at < (now() - 1.5) * HALF then s.at = floor(now() * HALF) end
      while true do
        local k = floor(s.at / span)
        local c = chunks[k]
        if not (c and c.pcm) then break end
        local off = s.at - k * span
        local part, skip = c.pcm[floor(off / HALF) + 1], off % HALF
        if not part or skip >= #part then s.at = (k + 1) * span
        else
          local buf = part
          if skip > 0 then buf = {} for i = skip + 1, #part do buf[#buf + 1] = part[i] end end
          if not s.p.playAudio(buf, volume) then break end
          s.at = s.at + #buf
        end
      end
    end
  end

  local function draw(v, c, k, t)
    local si = sizeOf[v]
    if not si or c.n == 0 then return end
    local w, h = sizes[si][1], sizes[si][2]
    local j = max(0, min(c.n - 1, floor((t - k * secs) * c.fps)))
    local last = shown[v]
    if last and last.k == k and last.j == j then return end
    local d, fb, g = c.data, w * h * 3, floor(j / c.grp)
    local p = c.v[si] + g * (48 + c.grp * fb)
    if not (last and last.k == k and last.g == g) then
      for i = 0, 15 do
        local r, gr, b = d:byte(p + i * 3, p + i * 3 + 2)
        v.t.setPaletteColour(2 ^ i, r * 65536 + gr * 256 + b)
      end
    end
    local q = p + 48 + (j - g * c.grp) * fb
    for y = 2, h + 1 do
      v.t.setCursorPos(1, y)
      v.t.blit(d:sub(q, q + w - 1), d:sub(q + w, q + 2 * w - 1), d:sub(q + 2 * w, q + 3 * w - 1))
      q = q + 3 * w
    end
    shown[v] = {k = k, j = j, g = g}
  end
  local function clock(s) s = floor(s) return ("%d:%02d"):format(floor(s / 60), s % 60) end
  local function chrome()
    local st = err and "erro" or ended and "fim" or paused and "pausado" or not t0 and "carregando" or ""
    if st == "" and volume ~= 1 then st = "vol " .. floor(volume * 100 + 0.5) end
    local low = (paused or ended) and " >  " or " || "
    low = low .. (live and " ao vivo " or " <<  >>  " .. clock(base + now()) .. "/" .. clock(dur) .. " ") .. st
    for _, v in ipairs(views) do
      local a, z = (" <  " .. title):sub(1, v.w - 5), low:sub(1, v.w)
      a, z = a .. (" "):rep(v.w - 5 - #a) .. " - + ", z .. (" "):rep(v.w - #z)
      if bars[v] ~= a .. z then
        bars[v] = a .. z
        for y, s in pairs({[1] = a, [v.h] = z}) do
          v.t.setCursorPos(1, y)
          v.t.blit(s, ("0"):rep(v.w), ("f"):rep(v.w))
        end
      end
    end
  end

  local function step()
    if sid and not err then
      if not paused and not ended then
        local t = now()
        local k = floor(t / secs)
        local c = chunks[k]
        if (lastk and k >= lastk) or (c and c.n < secs * c.fps and t - k * secs >= c.n / c.fps) then
          stop() ended = true
        elseif t0 and not c then
          -- pedaco atrasado: para o relogio e retoma do comeco dele
          t0, pos = nil, k * secs
          msg("carregando...")
        elseif not t0 and c then
          t0 = os.epoch("utc") - pos * 1000
          for _, s in ipairs(spk) do s.at = floor(pos * HALF) end
        end
        feed()
      end
      local t = now()
      local k = floor(t / secs)
      for i in pairs(chunks) do if i < k - 1 then chunks[i] = nil end end
      nxt = max(nxt, k)
      while nfly < 2 and nxt <= k + 3 and not (lastk and nxt >= lastk) do
        local u = "/c/" .. sid .. "/" .. nxt
        fly[u] = {k = nxt, tries = 1}
        ask(u)
        nxt, nfly = nxt + 1, nfly + 1
      end
      if chunks[k] then for _, v in ipairs(views) do draw(v, chunks[k], k, t) end end
    end
    chrome()
  end

  local function answer(u, body)
    if u == openPath then
      local id, d, s, kind, name = body:match("^(%x+) (%d+) (%d+) ?(%a*)\n(.*)$")
      openPath = nil
      if not id then err = "resposta inesperada do servi\231o" msg(err) return end
      sid, dur, secs, title, live = id, tonumber(d), tonumber(s), o.decode(name), kind == "vivo"
    elseif fly[u] then
      chunks[fly[u].k] = parse(body)
      fly[u], nfly = nil, nfly - 1
      decode()
    elseif u:find("/open?", 1, true) == 1 then -- resposta de um avanco antigo
      local id = body:match("^%x+")
      if id then ask("/close/" .. id) end
    end
  end
  -- code nil: o pedido nem chegou, e body diz por que
  local function failure(u, code, body)
    local said = code and o.decode(body) or ""
    local f = fly[u]
    if u == openPath then
      openPath = nil
      err = said ~= "" and said or "O servi\231o de v\237deo est\225 fora do ar (" .. tostring(code or body) .. ")"
      msg(err)
    elseif f and code == 410 then
      fly[u], nfly = nil, nfly - 1
      lastk = min(lastk or f.k, f.k)
    elseif f and code == 404 then -- a sessao expirou (pausa longa)
      open(base + now())
    elseif f and f.tries < 3 then
      f.tries = f.tries + 1
      ask(u)
    elseif f then
      stop()
      err = said ~= "" and said or "Perdi a conex\227o com o servi\231o de v\237deo"
      msg(err)
    end
  end

  local function toggle()
    if err then open(base + now())
    elseif ended then paused = false open(0)
    elseif paused then
      paused = false
      if live then open(0) end
    else paused = true stop() end
  end
  local function louder(d) volume = max(0, min(3, volume + d)) end
  local function touch(v, x, y)
    if y == 1 then
      if x >= v.w - 4 then louder(x <= v.w - 2 and -0.25 or 0.25) end
      return x <= 3
    end
    if y == v.h and x > 4 and x <= 12 and not live then seek(x <= 8 and -10 or 10)
    else toggle() end
  end

  layout()
  local ok, why = pcall(function()
    for _, v in ipairs(views) do v.t.setCursorBlink(false) v.t.setPaletteColour(1, 0xF0F0F0) v.t.setPaletteColour(32768, 0x111111) end
    msg(" ")
    open(base)
    local timer = os.startTimer(0.05)
    while true do
      local e = {os.pullEvent()}
      local k = e[1]
      -- respostas de outros programas passam por aqui tambem: read so devolve as do relay
      local path, status, body = o.relay.read(e)
      if path then
        if status and status < 400 then answer(path, body) else failure(path, status, body) end
      elseif k == "key" and not e[3] then
        local c = e[2]
        if c == keys.space then toggle() elseif c == keys.left then seek(-10) elseif c == keys.right then seek(10)
        elseif c == keys.up then louder(0.25) elseif c == keys.down then louder(-0.25)
        elseif c == keys.backspace then return end
      elseif k == "mouse_click" then if touch(views[#views], e[3], e[4]) then return end
      elseif k == "monitor_touch" then
        for _, v in ipairs(views) do if v.touch == e[2] and touch(v, e[3], e[4]) then return end end
      elseif (k == "monitor_resize" or k == "peripheral" or k == "peripheral_detach" or k == "term_resize") and o.detect() then
        local at = base + now()
        layout()
        open(at)
      end
      if k == "timer" and e[2] == timer then timer = os.startTimer(0.05) end
      step()
    end
  end)
  hush()
  close()
  if not ok then error(why, 0) end
  return err
end

return {find = find, get = get, missing = missing, play = play, upload = upload}
