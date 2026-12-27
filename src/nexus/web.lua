-- web: navegador com HTML e CSS de verdade, no computador e nos monitores
local DIR = "/nexus"
local W = dofile(DIR .. "/webnet.lua")
local E = assert(loadfile(DIR .. "/engine/init.lua", nil, _ENV))(DIR .. "/engine")
local tocar = assert(loadfile(DIR .. "/tv.lua", nil, _ENV))()
local TV = settings.get("nexus.tv", "http://craft-tv:8791") -- servico de video (pasta video/)
local native = term.current()
local floor, max, min = math.floor, math.max, math.min

local HOME = [[<style>body{margin:0;background:#1c1917;color:#fafaf9}h1{color:#ff9233;text-align:center;margin:16px}
p{margin:0 16px 16px;text-align:center;color:#a8a29e}.g{display:grid;grid-template-columns:repeat(auto-fit,minmax(120px,1fr));gap:16px 8px;padding:0 16px}
.g a{background:#ff9233;color:#1c1917;padding:8px;text-align:center;display:block}
.u{background:#4ade80;color:#1c1917;padding:8px;text-align:center;display:block;margin:16px 16px 0}.v{color:#78716c;margin-top:16px}.g .b{background:#60a5fa}.g .c{background:#c084fc}</style>
<title>Inicio</title><h1>Nexus</h1><p>Toque na barra de cima e escreva um site ou uma busca</p>
<div class=g><a class=c href="https://www.youtube.com/">YouTube</a><a href="https://neotrip.ai">NeoTrip</a><a class=b href="https://pt.wikipedia.org">Wikipedia</a>
<a class=c href="https://minecraft.wiki">Minecraft Wiki</a><a href="https://tweaked.cc">CC: Tweaked</a>
<a class=b href="https://news.ycombinator.com">Hacker News</a><a class=c href="https://html.duckduckgo.com/html/">DuckDuckGo</a></div>]]
-- versao: a publicada e lida como texto, nunca executada
local VERSION = dofile(DIR .. "/version.lua")
local VERSION_URL = "https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/src/nexus/version.lua"
local newer -- versao publicada, quando maior que a instalada
local function home()
  local button = newer and '<a class=u href="browser:update">Atualizar para a vers\227o ' .. newer .. "</a>" or ""
  return (HOME:gsub("<h1>", button .. "<h1>", 1)) .. "<p class=v>vers\227o " .. VERSION
end
local function esc(s) return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub('"', "&quot;")) end
local function errorHtml(url, msg)
  return '<title>Erro</title><style>body{margin:16px;background:#1c1917;color:#fafaf9}h3{color:#f87171}a{background:#ff9233;color:#1c1917;padding:8px;display:inline-block}</style><h3>N\227o consegui abrir</h3><p>'
    .. esc(url) .. "<p>" .. esc(msg) .. '<p><a href="' .. esc(url) .. '">Tentar de novo</a>'
end

-- ===== YouTube =====
-- devolve "video", id  ou  "pagina", endereco no servico  ou  nada
local function youtube(u)
  local host, path = u:match("^https?://([^/?]+)(.*)$")
  if not host then return end
  host = host:lower():gsub("^www%.", ""):gsub("^m%.", "")
  local id
  if host == "youtu.be" then id = path:match("^/([%w_%-]+)")
  elseif host ~= "youtube.com" then return
  elseif path:match("^/watch%?") then id = path:match("[?&]v=([%w_%-]+)")
  else id = path:match("^/shorts/([%w_%-]+)") or path:match("^/embed/([%w_%-]+)") end
  if id and #id == 11 then return "video", id end
  if path == "" or path == "/" then return "pagina", TV .. "/home" end
  local q = path:match("^/results%?.-search_query=([^&]*)")
  if q then return "pagina", TV .. "/search?q=" .. q end
end
local function address(s)
  local q = s:match("^%s*[yY][tT] +(.-)%s*$")
  if q and q ~= "" then return "https://www.youtube.com/results?search_query=" .. W.urlencode(q) end
  return W.normalize(s)
end

-- ===== estado =====
local views = {}                       -- telas: {t=, w=, h=, touch=nome}
local url, status = "local/home", ""
local key = url                        -- chave da pagina atual em "saved"
local parsed                           -- pagina lida (serve para redesenhar em outro tamanho)
local back, fwd = {}, {}
local gen, job, alive = 0, nil, true
local running                          -- job que o worker esta fazendo (para cancelar)
local video                            -- id do video no player: enquanto isso, a pagina nao e desenhada
local F                                -- formularios (engine/forms.lua), criado junto dos controles
local cssCache, cssOrder = {}, {}

local function detect()
  local old = {}
  for _, v in ipairs(views) do old[v.touch or "pc"] = v end
  local new = {}
  for _, name in ipairs(peripheral.getNames()) do
    if peripheral.hasType(name, "monitor") then
      local m = peripheral.wrap(name)
      local ok, w, h = pcall(function() m.setTextScale(0.5) return m.getSize() end)
      if ok and w >= 15 and h >= 5 then new[#new + 1] = {t = m, w = w, h = h, touch = name} end
    end
  end
  table.sort(new, function(a, b) return a.w > b.w end)
  local w, h = native.getSize()
  new[#new + 1] = {t = native, w = w, h = h}
  local same = #new == #views
  for _, v in ipairs(new) do
    local o = old[v.touch or "pc"]
    if o then v.page, v.scroll = o.page, o.scroll end
    if not (o and o.w == v.w and o.h == v.h) then same = false end
    v.scroll = v.scroll or 0
  end
  views = new
  return not same
end

-- ===== desenho =====
local HEX = "0123456789abcdef"
local DEF = {0xF0F0F0, 0x111111, 0xFF9233, 0x78716C}
local function lum(c) return 0.3 * floor(c / 65536) + 0.59 * (floor(c / 256) % 256) + 0.11 * (c % 256) end
local function pad(s, n) s = s:sub(1, max(0, n)) return s .. (" "):rep(n - #s) end
local function line(v, y, s, f, b)
  v.t.setCursorPos(1, y)
  s = pad(s, v.w)
  v.t.blit(s, f:rep(v.w), b:rep(v.w))
end
local function chrome(v)
  if video then return end
  local dark, light = v.dark or "f", v.light or "0"
  local shown = url:gsub("^https?://", ""):gsub("^local/home$", "")
  local room = v.w - 9
  if shown == "" then shown = "site ou busca" end
  line(v, 1, " < > R " .. pad(shown, room), light, dark)
  F.drawBar(v, 8, room, light, dark)
  local pg = v.page
  local pos = pg and pg.h > v.h - 2 and floor(100 * v.scroll / max(1, pg.h - v.h + 2)) .. "%" or ""
  local st = status ~= "" and status or (pg and pg.title or "")
  local mid = pad(" ^  v  " .. st, v.w - #pos - 1)
  line(v, v.h, mid .. pos .. " ", light, dark)
  F.caret(v)
end
local function setPalette(v, st)
  local pal = st and st.pal or DEF
  local di, li
  for i = 1, #pal do
    if not di or lum(pal[i]) < lum(pal[di]) then di = i end
    if not li or lum(pal[i]) > lum(pal[li]) then li = i end
  end
  for i = 1, 16 do pcall(v.t.setPaletteColour, 2 ^ (i - 1), pal[i] or 0) end
  -- pagina sem contraste (so claras ou so escuras): usa as sobras da paleta na barra
  if lum(pal[li]) - lum(pal[di]) < 90 and #pal <= 14 then
    di, li = 15, 16
    pcall(v.t.setPaletteColour, 2 ^ 14, 0x1C1917)
    pcall(v.t.setPaletteColour, 2 ^ 15, 0xFAFAF9)
  end
  v.dark, v.light = HEX:sub(di, di), HEX:sub(li, li)
end
-- faixa pronta que cobre o que aparece agora (com folga de meia tela para cada lado)
local wantImg
local function strip(pg, top, rows)
  local a, b = top + 1, min(pg.h, top + rows)
  local st = pg.strip
  if st and st.a <= a and st.b >= b then return st end
  local m = floor(rows / 2)
  st = E.strip(pg, max(1, a - m), max(a, min(pg.h, b + m)), wantImg, a, b)
  pg.strip = st
  return st
end
local function body(v)
  if video then return end
  local pg = v.page
  local rows = v.h - 2
  local st = pg and strip(pg, v.scroll, rows)
  if pg and v.strip ~= st then setPalette(v, st) v.strip = st chrome(v) end
  if not pg then
    for y = 2, v.h - 1 do line(v, y, "", v.light or "0", v.dark or "f") end
    F.draw(v)
    return
  end
  local side = max(0, floor((v.w - pg.w) / 2))
  local rest = max(0, v.w - side - pg.w)
  local d = v.dark
  for r = 1, rows do
    local y = r + v.scroll
    v.t.setCursorPos(1, r + 1)
    if st.text[y] then
      local a, z = (" "):rep(side), (" "):rep(rest)
      local da, dz = d:rep(side), d:rep(rest)
      v.t.blit(a .. st.text[y] .. z, da .. st.fg[y] .. dz, da .. st.bg[y] .. dz)
    else
      local l = st.bg[st.b]:sub(-1)
      v.t.blit((" "):rep(v.w), d:rep(v.w), d:rep(side) .. l:rep(v.w - side - rest) .. d:rep(rest))
    end
  end
  F.draw(v)
end
local function onAll(fn) for _, v in ipairs(views) do pcall(fn, v) end end
local function drawAll() if video then return end onAll(function(v) v.t.setCursorBlink(false) v.strip = nil if not v.page then setPalette(v) end body(v) chrome(v) end) end
local function drawBars() onAll(chrome) end
local function setStatus(s) status = s drawBars() end

-- ===== carregar =====
local last, light = 0, 0
local CANCEL = {}
local function tick(k)
  if k then light = light + 1 if light < 60 then return end light = 0 end
  local now = os.epoch("utc")
  if now - last > 40 then
    if running and running.gen ~= gen then error(CANCEL, 0) end
    os.queueEvent("web_tick")
    os.pullEvent("web_tick")
    last = os.epoch("utc")
  end
end
local HEAD = {["User-Agent"] = "Mozilla/5.0 (compatible; CCTextBrowser/2.0)", ["Accept-Language"] = "pt-BR,pt;q=0.9,en;q=0.8"}
local function ask(u) return pcall(http.request, {url = u, headers = HEAD, binary = true, timeout = 8}) end
local function loadCss(base, hrefs)
  local out, wait, left = {}, {}, 0
  for _, href in ipairs(hrefs) do
    local u = W.resolve(base, href)
    if u and cssCache[u] then out[href] = cssCache[u]
    elseif u and not wait[u] then wait[u] = {href} left = left + 1 ask(u)
    elseif u then table.insert(wait[u], href) end
  end
  local tm = os.startTimer(18)
  while left > 0 do
    local e, u, r = os.pullEvent()
    if e == "timer" and u == tm then break end
    if wait[u] and (e == "http_success" or e == "http_failure") then
      local s = ""
      if e == "http_success" then s = W.decode(r.readAll() or "") r.close() end
      if s ~= "" then
        cssCache[u] = s
        cssOrder[#cssOrder + 1] = u
        if #cssOrder > 10 then cssCache[table.remove(cssOrder, 1)] = nil end
      end
      for _, href in ipairs(wait[u]) do out[href] = s end
      wait[u] = nil
      left = left - 1
    end
  end
  return out
end

-- ===== imagens: so as que aparecem, varias ao mesmo tempo =====
local start
local ready = {}      -- fotos decodificadas (servem para as duas telas)
local born, notes = 0, {}
local function note(s) if #notes < 80 then notes[#notes + 1] = ("%.2f "):format((os.epoch("utc") - born) / 1000) .. s end end
local pics, bytes, byteSize, queue, flying, nfly = {}, {}, 0, {}, {}, 0
local STEPS = {128, 256, 384, 640, 750, 828, 1080, 1200, 1920}
function wantImg(b, w, h, tw, th)
  local id = b.svg and tostring(b.n) or b.src
  local key = id .. "|" .. tw .. "x" .. th
  local p = pics[key]
  if not p then
    p = {b = b, w = w, h = h, tw = tw, th = th, url = b.src and W.resolve(url, b.src)}
    pics[key] = p
    if p.url then
      -- Next.js entrega o tamanho que a gente pedir
      local a, name, z = p.url:match("^(.*/_next/image%?url=([^&]+)&w=)%d+(.*)$")
      if a then
        local need = 0.8 * max(w, b.aw and b.ah and b.s.fit == "cover" and h * b.aw / b.ah or 0)
        if name:lower():find("png") then need = 1.25 * tw * need / w end
        local pick = STEPS[#STEPS]
        for i = #STEPS, 1, -1 do if STEPS[i] >= need * 0.95 then pick = STEPS[i] end end
        p.alt = p.url
        p.url = a .. pick .. z
      end
    end
    if p.url or b.svg then queue[#queue + 1] = p os.queueEvent("web_img") end
  end
  return p.img
end
local function imager()
  local inbox = {}
  local function take(e)
    local u = e[2]
    if (e[1] == "http_success" or e[1] == "http_failure") and flying[u] then
      flying[u] = nil
      nfly = nfly - 1
      local s = ""
      if e[1] == "http_success" then s = e[3].readAll() or "" e[3].close() end
      if byteSize > 3000000 then bytes, byteSize = {}, 0 end
      note(e[1] .. " " .. u:sub(-50) .. " " .. #s)
      bytes[u] = s
      byteSize = byteSize + #s
    end
  end
  local n0, again = 0, false
  local function itick()
    local now = os.epoch("utc")
    if now - n0 < 40 then return end
    os.queueEvent("img_tick")
    while true do
      local e = {os.pullEvent()}
      if e[1] == "img_tick" then break end
      if e[1] == "web_img" then again = true end
      take(e)
    end
    n0 = os.epoch("utc")
  end
  local shown, dirty = 0, false
  while true do
    local rest, did, relay = {}, false, false
    local q = queue
    queue = {}
    for _, p in ipairs(q) do
      if p.url and not bytes[p.url] then
        if not flying[p.url] and nfly < 10 then
          note("pede " .. p.url:sub(-50))
          if ask(p.url) then flying[p.url] = true nfly = nfly + 1 else bytes[p.url] = "" end
        end
        rest[#rest + 1] = p
      else
        local s = p.b.svg or bytes[p.url]
        if s == "" and p.alt then p.url, p.alt = p.alt, nil rest[#rest + 1] = p
        elseif s ~= "" then
          local t0 = os.epoch("utc")
          local raw = p.url and ready[p.url]
          -- a copia guardada so serve se foi feita para um tamanho igual ou maior
          if raw and raw.w < raw.nw and (raw.tw < p.tw or raw.th < p.th) then raw = nil end
          local ok, im = true, raw
          if not raw then ok, im = pcall(E.decode, s, p.w, p.h, p.tw, p.th, p.b.s.color, itick) end
          if ok and im and not im.exact then
            if p.url and not raw then ready[p.url], im.tw, im.th = im, p.tw, p.th end
            local nw, nh = im.nw, im.nh
            im = E.resample(im, p.tw, p.th, p.b.s.fit, itick)
            im.nw, im.nh = nw, nh
          end
          note(("%s %s %d ms"):format(ok and im and "ok" or "sem suporte", tostring(p.url or "svg"):sub(-50), os.epoch("utc") - t0))
          if ok and im then
            p.img = im
            did = true
            local at = p.b.n.attrs
            if im.nw and not (p.b.aw or p.b.ah) and type(p.b.s.w) == "nil" and type(p.b.s.h) == "nil" and not at.width then
              at.width, at.height, relay = tostring(im.nw), tostring(im.nh), true
            elseif im.nw and im.nh > 0 and not at.nxratio and not (p.b.aw and p.b.ah) and (at.width or ""):find("%", 1, true) then
              at.nxratio, relay = im.nw / im.nh, true
            end
          end
        end
      end
    end
    for _, p in ipairs(queue) do rest[#rest + 1] = p end
    queue = rest
    if relay and #rest == 0 then start({redraw = true})
    elseif did then
      dirty = true
      -- junta varias fotos em um redesenho so
      if #queue == 0 or os.epoch("utc") - shown > 1200 then
        for _, v in ipairs(views) do if v.page then v.page.strip = nil end end
        onAll(body)
        shown, dirty = os.epoch("utc"), false
      end
    end
    if #queue == 0 then
      if dirty then for _, v in ipairs(views) do if v.page then v.page.strip = nil end end onAll(body) dirty = false end
      if did then
        note("pronto")
        local f = fs.open("/nexus/tempos.log", "w")
        if f then f.write(table.concat(notes, "\n")) f.close() end
      end
      os.queueEvent("web_pics")
    end
    -- pedido novo que chegou durante a decodificacao: atende sem esperar outro aviso
    if again then again = false os.queueEvent("web_img") end
    local e = {os.pullEvent()}
    take(e)
    while e[1] ~= "web_img" and not (e[1] == "http_success" or e[1] == "http_failure") do e = {os.pullEvent()} take(e) end
  end
end
local function render(p, ready_)
  -- cada largura diferente tem o seu desenho; o computador usa o do monitor quando cabe
  -- o monitor vem primeiro: ready_() avisa que a pagina esta pronta antes de fazer a do computador
  local made, told = {}, false
  F.page(p.root)
  for i, v in ipairs(views) do
    local key = v.w
    if not v.touch and views[1].touch and views[1].w <= v.w then key = views[1].w end
    local pg = made[key]
    if not pg then
      if ready_ and not told and not v.touch and i > 1 then
        v.page = nil
        ready_()
        told = true
      end
      local o = {cols = key, rows = max(3, v.h - 2), tick = tick, status = told and function() end or setStatus}
      local ok, r = pcall(E.render, p, o)
      if not ok then
        if r == CANCEL then error(CANCEL, 0) end
        -- CSS que o motor nao aguentou: mostra sem estilo em vez de falhar
        local plain = {}
        for k, x in pairs(p) do plain[k] = x end
        plain.sheets = {}
        local ok2, r2 = pcall(E.render, plain, o)
        if r2 == CANCEL then error(CANCEL, 0) end
        if not ok2 then error(r, 0) end
        r = r2
        r.title = "[sem estilo] " .. (r.title or "")
      end
      pg = r
      pg.home = p.home
      made[key] = pg
    end
    v.page = pg
    v.scroll = max(0, min(v.scroll, pg.h - v.h + 2))
    pcall(body, v)
    if told then pcall(chrome, v) end
  end
end
local function parse(html, u)
  return E.parse({html = html, entities = W.entities, tick = tick, status = setStatus, load = function(h) return loadCss(u, h) end})
end
local saved, savedOrder = {}, {}
local function work(j)
  local told = false
  local function done()
    if told then return end
    told, j.finished = true, true
    setStatus("")
    drawAll()
    note("pagina na tela")
    os.queueEvent("web_done", url)
  end
  if j.redraw then
    if parsed then render(parsed) end
  else
    local old = j.cached and saved[j.key .. "|" .. views[1].w]
    if old and (j.url ~= "local/home" or old.newer == newer) then
      j.finished = true
      parsed = old.parsed
      F.page(parsed.root)
      for i, v in ipairs(views) do v.page = old[i] v.scroll = old.s[i] or 0 end
      status = ""
      drawAll()
      os.queueEvent("web_done", url)
      return
    end
    pics, queue, ready, notes, born = {}, {}, {}, {}, os.epoch("utc")
    local html
    if j.url == "local/home" then html = home() else
      setStatus("abrindo...")
      local _, real = youtube(j.url)
      local b, kind, code, final = W.get(real or j.url, j.post)
      if j.gen ~= gen then error(CANCEL, 0) end
      if b and not real and final ~= j.url then -- redirecionou
        url, j.url = final, final
        if not j.post then key, j.key = final, final end
      end
      if real and not b then html = errorHtml(j.url, "O servi\231o de v\237deo est\225 fora do ar: " .. tostring(kind))
      elseif real and code >= 400 then html = errorHtml(j.url, b)
      elseif not b then html = errorHtml(j.url, kind)
      elseif not b:find("%S") then html = errorHtml(j.url, "p\225gina vazia (HTTP " .. code .. ")")
      elseif kind:find("plain") or kind:find("json") then html = "<pre>" .. b:gsub("&", "&amp;"):gsub("<", "&lt;") .. "</pre>"
      else html = b end
    end
    local p = parse(html, j.url)
    p.title = p.title or j.url
    p.home = j.url == "local/home"
    parsed = p
    for _, v in ipairs(views) do v.scroll = 0 end
    render(p, done)
    local keep = {parsed = p, s = {}, newer = newer}
    for i, v in ipairs(views) do keep[i] = v.page end
    local k = j.key .. "|" .. views[1].w
    if not saved[k] then savedOrder[#savedOrder + 1] = k end
    saved[k] = keep
    if #savedOrder > 5 then saved[table.remove(savedOrder, 1)] = nil end
  end
  if told then drawBars() else done() end
end
function start(j)
  gen = gen + 1
  j.gen = gen
  job = j
  os.queueEvent("web_job")
end
-- post: corpo de um formulario; k: chave da pagina guardada (voltar e avancar)
local function go(u, keep, cached, post, k)
  if not keep and (u ~= url or post) then back[#back + 1] = {url, key} fwd = {} end
  local old = saved[key .. "|" .. views[1].w]
  if old then for i, v in ipairs(views) do old.s[i] = v.scroll end end
  -- o resultado de um POST tem chave propria: voltar e recarregar nunca reenviam
  url, key = u, k or post and u .. "\1" .. gen or u
  local kind, id = youtube(u)
  if kind == "video" then
    -- cancela o que estava carregando; o player roda na aba ui
    gen = gen + 1
    job = {gen = gen, done = true}
    queue, video = {}, id
    os.queueEvent("web_tv")
    return
  end
  start({url = u, key = key, cached = cached, post = post})
  if u == "local/home" then pcall(http.request, {url = VERSION_URL, timeout = 5}) end
end
local function worker()
  while true do
    local j = job
    if j and not j.done then
      j.done = true
      running = j
      local ok, err = pcall(work, j)
      if not ok and err == "Terminated" then error(err, 0) end
      if not ok and err ~= CANCEL then
        local ok2 = pcall(function() parsed = parse(errorHtml(url, err), url) render(parsed) end)
        setStatus(ok2 and "" or "erro: " .. tostring(err))
        drawAll()
      end
    end
    if not (job and not job.done) then os.pullEvent("web_job") end
  end
end

-- ===== controles =====
local function scroll(v, d)
  local pg = v.page
  if not pg then return end
  local top = max(1, pg.h - v.h + 2)
  local to = max(0, min(pg.h - v.h + 2, v.scroll + d))
  local frac = to / top
  for _, o in ipairs(views) do
    if o.page then
      local n = o.page == pg and to or floor(frac * max(0, o.page.h - o.h + 2) + 0.5)
      n = max(0, min(n, o.page.h - o.h + 2))
      if n ~= o.scroll then o.scroll = n pcall(body, o) pcall(chrome, o) end
    end
  end
end
local function step(from, to)
  if #from == 0 then return end
  to[#to + 1] = {url, key}
  local e = table.remove(from)
  go(e[1], true, true, nil, e[2])
end
local function goBack() step(back, fwd) end
local function goFwd() step(fwd, back) end
F = assert(loadfile(DIR .. "/engine/forms.lua", nil, _ENV))(W, {
  views = function() return views end, redraw = function(v) body(v) chrome(v) end, status = setStatus,
  url = function() return url end, go = function(u, post) go(u, false, false, post) end,
  bars = drawBars, enter = function(t) go(address(t)) end})
-- resposta da consulta de versao; sem rede ou com lixo, nada acontece
local function versionReply(e)
  if e[2] ~= VERSION_URL or (e[1] ~= "http_success" and e[1] ~= "http_failure") then return false end
  local r = e[1] == "http_success" and e[3] or e[4]
  if not r then return true end
  local v = e[1] == "http_success" and tonumber((r.readAll() or ""):match("^%s*return%s+(%d+)%s*$"))
  r.close()
  if not v then return true end
  v = v > VERSION and v or nil
  if v ~= newer then
    newer = v
    if url == "local/home" then start({url = url, key = url}) end
  end
  return true
end
local function click(v, x, y)
  if y == 1 then
    F.blur()
    if x <= 7 then F.close() end
    if x <= 3 then goBack() elseif x <= 5 then goFwd() elseif x <= 7 then go(url, true)
    else F.clickBar(v, x, (url:gsub("^https://", ""):gsub("^local/home$", ""))) end
    return
  end
  F.close()
  if y == v.h then
    if x <= 3 then scroll(v, -(v.h - 5)) elseif x <= 6 then scroll(v, v.h - 5) end
    return
  end
  local pg = v.page
  if not pg or F.click(v, x, y) then return end
  local px, py = x - max(0, floor((v.w - pg.w) / 2)), y - 1 + v.scroll
  local hit
  for _, l in ipairs(pg.strip and pg.strip.links[py] or {}) do if px >= l[1] and px <= l[2] then hit = l[3] end end
  -- so a pagina inicial desenhada na tela pode pedir a atualizacao
  if hit == "browser:update" and pg.home then alive = false return end
  local typed = hit and hit:match("^browser:edit:(.-)%s*$")
  if typed then F.open(typed .. " ")
  elseif hit then
    local u = W.resolve(url, hit)
    if u then go(u) end
  end
end
local function ui()
  local timer
  while alive do
    local e = {os.pullEvent()}
    local k, main = e[1], views[#views]
    if versionReply(e) then -- aviso de versao nova
    elseif F.event(e) then -- o campo com foco ou a barra usou
    elseif k == "char" or k == "paste" then F.open(e[2])
    elseif k == "key" then
      local c = e[2]
      if c == keys.up then scroll(views[1], -2) elseif c == keys.down then scroll(views[1], 2)
      elseif c == keys.pageUp then scroll(views[1], -(views[1].h - 5)) elseif c == keys.pageDown then scroll(views[1], views[1].h - 5)
      elseif c == keys.home then scroll(views[1], -1e6) elseif c == keys["end"] then scroll(views[1], 1e6)
      elseif c == keys.f5 then go(url, true) elseif c == keys.backspace or c == keys.left then goBack() elseif c == keys.right then goFwd() end
    elseif k == "web_tv" and video then
      tocar({tv = TV, id = video, t = 0, views = function() return views end, detect = detect, decode = W.decode})
      video = nil
      if #back > 0 then goBack() else go("local/home", true) end
    elseif k == "mouse_click" then click(main, e[3], e[4])
    elseif k == "mouse_scroll" then scroll(main, e[2] * 3)
    elseif k == "monitor_touch" then for _, v in ipairs(views) do if v.touch == e[2] then click(v, e[3], e[4]) break end end
    elseif k == "monitor_resize" or k == "peripheral" or k == "peripheral_detach" or k == "term_resize" then
      -- montar um monitor gera varios avisos seguidos: espera parar e redesenha uma vez
      if timer then os.cancelTimer(timer) end
      timer = os.startTimer(0.6)
    elseif k == "timer" and e[2] == timer then
      timer = nil
      if detect() then
        drawAll()
        if not (job and job.url and not job.finished) then start({redraw = true})
        elseif not job.post then start({url = job.url, key = job.key}) end -- um POST em andamento nao e reenviado
      else drawAll() end
    end
  end
end

detect()
drawAll()
local arg1 = table.concat({...}, " ")
url = arg1 ~= "" and address(arg1) or "local/home"
go(url, true)
local ok, err = pcall(parallel.waitForAny, ui, worker, imager)
for _, v in ipairs(views) do
  pcall(function()
    for i = 0, 15 do v.t.setPaletteColour(2 ^ i, term.nativePaletteColour(2 ^ i)) end
    v.t.setBackgroundColor(colors.black) v.t.setTextColor(colors.white) v.t.clear() v.t.setCursorPos(1, 1)
    if not alive and v.touch then v.t.write("Atualizando o Nexus...") end
  end)
end
if not ok then error(err, 0) end
if not alive then return "update" end -- o nexus.lua atualiza e reabre
