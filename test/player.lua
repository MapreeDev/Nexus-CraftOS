-- the whole browser: button in place of the player, video screen, volume, back, home and files
_ENV = _ENV or _G
dofile("test/sim.lua")
local fails, show = 0, print
local function eq(a, b, m) if a ~= b then fails = fails + 1 show("FAILED " .. m .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end end
-- the clocks do not fire on their own: the player re-arms its own for ever
local timers = 0
os.startTimer = function() timers = timers + 1 return timers end
-- fake clock: each round of events is worth 100 ms (the repaint after the script waits 200)
local rounds = 0
os.epoch = function() return os.clock() * 1000 + rounds * 100 end
local VOL = {}
local spk = {playAudio = function(_, vol) VOL[#VOL + 1] = vol or "nil" return true end, stop = function() end}
peripheral = {getNames = function() return {"spk"} end, hasType = function(n, k) return k == "speaker" and n == "spk" end, wrap = function() return spk end}
MONS = {}
package.preload["cc.audio.dfpwm"] = function() return {make_decoder = function() return function(s) local t = {} for i = 1, 8 do t[i] = 0 end return t end end} end

local pages = {
  ["https://site.test/ver"] = [[<title>Ver</title><body><p>topo<p>a<p>b<p>c<p>d<p>e<p>f<p>g<p>h<p>i<video poster="capa.png" width=320 height=96 src="filme.mp4"></video><p>fim<p>j<p>k<p>l<p>m<p>n<p>o<p>p<p>q<p>r]],
  ["https://site.test/topo"] = [[<title>Topo</title><video width=320 height=96 src="filme.mp4"></video><p>embaixo]],
  ["https://site.test/frame"] = [[<title>Frame</title><p>aqui<iframe src="/player" allowfullscreen width=320 height=96></iframe>]],
  ["https://site.test/player"] = [[<video><source src="/hls/a.m3u8" type="application/vnd.apple.mpegurl"></video>]],
  ["https://site.test/nada"] = [[<title>Nada</title><p>aqui<iframe src="/vazio" allowfullscreen width=320 height=96></iframe>]],
  ["https://site.test/vazio"] = [[<p>nada aqui]],
  ["https://site.test/pede"] = [[<title>Pede</title><p>lista<script>fetch('/hls/pedida.m3u8')</script>]],
  ["https://site.test/fora"] = [[<title>Fora</title><p>aqui<iframe src="/montado" allowfullscreen width=320 height=96></iframe>]],
  ["https://site.test/montado"] = [[<title>Montado</title><p>dentro<script>var x = new XMLHttpRequest(); x.open('GET', '/v/montado.' + 'mpd'); x.send()</script>]],
  ["https://site.test/js"] = [[<title>JS</title><div id=c></div><script>var v = document.createElement('video'); v.width = 320; v.height = 96; v.src = '/js.mp4'; document.getElementById('c').appendChild(v)</script>]],
}
local fetched = {}
http.checkURL = function() return true end
http.get = function(o)
  local u = type(o) == "table" and o.url or o
  fetched[#fetched + 1] = u
  if not pages[u] then return nil, "no network" end
  return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, getResponseCode = function() return 200 end,
    readAll = function() return pages[u] end, close = function() end}
end
http.request = function(o)
  if o.url == "https://site.test/ver" then return true end
  Q[#Q + 1] = {"http_failure", o.url, "no network"}
  return true
end
-- the relay (mod): 30 s of black video with sound
local REL, sizes = {}, {}
local refuse, live, hold, refusal, old
nexus_relay = {request = function(path)
  REL[#REL + 1] = path
  local id, body, code = #REL, "ok", 200
  if path:find("^/open") then
    sizes = {}
    for w, h in path:match("&s=([%dx,]+)"):gmatch("(%d+)x(%d+)") do sizes[#sizes + 1] = w * h * 3 end
    body = live and "abc 0 2 vivo\nCanal" or "abc 30 2\nFilme"
    if refuse then code, body = refusal or 502, refuse end
  elseif old and path:find("^/sc/") then code, body = 404, "[nothing_here] nothing here"
  elseif path:find("^/c/") then
    local head, parts = {40, 20, 40, 12000}, {string.rep("\0", 12000)}
    for _, n in ipairs(sizes) do
      parts[#parts + 1] = string.rep("\0", 48) .. string.rep(" ", n * 40)
      head[#head + 1] = #parts[#parts]
    end
    body = table.concat(head, " ") .. "\n" .. table.concat(parts)
  end
  if not (hold and path:find("^/c/")) then Q[#Q + 1] = {"nexus_relay_response", id, code, body} end
  return id
end}
local disk = {["a.txt"] = "conteudo do arquivo", ["musica.dfpwm"] = string.rep("x", 30000)}
fs = {
  open = function(p, m)
    if m == "rb" then return disk[p] and {readAll = function() return disk[p] end, close = function() end} end
    return {write = function() end, close = function() end}
  end,
  list = function(p) local out = {} for k in pairs(disk) do out[#out + 1] = k end return out end,
  isDir = function(p) return p == "" end,
  exists = function(p) return disk[p] ~= nil end,
  getSize = function(p) return #disk[p] end,
}
textutils = {unserialize = function() return nil end}
settings = {get = function(k, d) if k == "nexus.lang" then return "pt" end return d end}

local function find(t, s)
  for y = 1, t.h do
    local x = t.rows[y] and t.rows[y][1]:find(s, 1, true)
    if x then return x, y end
  end
end
local function dump() local r = {} for y = 1, PC.h do r[#r + 1] = PC.rows[y] and PC.rows[y][1] or "" end return table.concat(r, "\n") end
local function send(...) for _, e in ipairs{...} do Q[#Q + 1] = e end coroutine.yield(true) end
-- wait for the text to show (up to 20 rounds without events)
local function see(s, m)
  for _ = 1, 20 do
    if find(PC, s) then return true end
    send({"nada"})
  end
  eq(nil, s, (m or "on screen") .. "\n" .. dump())
end
local function touch(s)
  if not see(s, "tocar em") then return end
  local x, y = find(PC, s)
  send({"mouse_click", 1, x, y})
end
local function typed(s)
  local ev = {}
  for c in s:gmatch(".") do ev[#ev + 1] = {"char", c} end
  ev[#ev + 1] = {"key", "enter"}
  send(unpack(ev))
end
local function last(prefix) for i = #REL, 1, -1 do if REL[i]:find(prefix, 1, true) == 1 then return REL[i] end end return "" end
local function browse(steps, arg)
  local script, over = coroutine.wrap(function() coroutine.yield(true) steps() coroutine.yield(false) end), false
  Q = {}
  function IDLE()
    if over then return end
    if not script() then over = true return end
    rounds = rounds + 1
    return table.remove(Q, 1) or {"nada"}
  end
  local ok, r = pcall(assert(loadfile("/nexus/web.lua")), arg)
  eq(ok, true, "navegador: " .. tostring(r))
end

browse(function()
  -- home
  see("V\237deo")
  see("Arquivos")
  -- page with <video>: button in place, play, volume, leave at the same scroll
  typed("https://site.test/ver")
  see("topo")
  send({"mouse_scroll", 1, 5, 5}, {"mouse_scroll", 1, 5, 5})
  send({"nada"})
  local before = dump()
  eq(find(PC, "topo"), nil, "rolou")
  touch("Tocar v\237deo")
  see("Filme", "player opened")
  eq(last("/open?"):match("^/open%?u=([^&]*)&r=([^&]*)"), "https%3A%2F%2Fsite.test%2Ffilme.mp4", "address for the relay")
  eq(last("/open?"):match("&r=([^&]*)"), "https%3A%2F%2Fsite.test%2Fver", "origin page")
  see("pausar" and "||")
  for _ = 1, 12 do send({"timer", timers}) end
  eq(VOL[#VOL], 1, "initial volume")
  send({"key", "up"})
  for _ = 1, 3 do send({"timer", -1}) end
  local x, y = find(PC, " +")
  eq(y, 1, "volume button on the top bar, without pressing the bottom one")
  send({"mouse_click", 1, x + 1, y})
  eq(find(PC, "vol 150") ~= nil, true, "volume on the bar\n" .. dump())
  send({"key", "down"})
  send({"mouse_click", 1, 2, 1})
  see("Tocar v\237deo", "went back to the page")
  eq(dump(), before, "same scroll")
  eq(last("/close/"), "/close/abc", "closed the session")
  -- iframe: follows the player
  typed("https://site.test/frame")
  touch("Tocar v\237deo")
  see("Filme")
  eq(last("/open?"):match("^/open%?u=([^&]*)"), "https%3A%2F%2Fsite.test%2Fhls%2Fa.m3u8", "iframe video")
  eq(last("/open?"):match("&r=([^&]*)"), "https%3A%2F%2Fsite.test%2Fplayer", "referer is the player")
  send({"key", "backspace"})
  see("aqui")
  typed("https://site.test/nada")
  touch("Tocar v\237deo")
  see("monta por script", "reason on one line")
  -- the address the page asked for by itself
  typed("https://site.test/pede")
  touch("Tocar v\237deo")
  see("Filme")
  eq(last("/open?"):match("^/open%?u=([^&]*)"), "https%3A%2F%2Fsite.test%2Fhls%2Fpedida.m3u8", "requested playlist")
  send({"key", "backspace"})
  -- player mounted by script inside an iframe: the browser opens it and runs it
  typed("https://site.test/fora")
  touch("Tocar v\237deo")
  see("dentro", "player page opened")
  touch("Tocar v\237deo")
  see("Filme")
  eq(last("/open?"):match("^/open%?u=([^&]*)"), "https%3A%2F%2Fsite.test%2Fv%2Fmontado.mpd", "request inside the player")
  eq(last("/open?"):match("&r=([^&]*)"), "https%3A%2F%2Fsite.test%2Fmontado", "referer is the player")
  send({"key", "backspace"})
  -- relay refusal: shows in the player and stays on the bar when going back
  refuse = "Este v\237deo tem DRM"
  typed("https://site.test/topo")
  touch("Tocar v\237deo")
  see("tem DRM")
  send({"key", "backspace"})
  see("embaixo")
  see("tem DRM", "reason on the bar")
  refuse = nil
  -- created by script
  typed("https://site.test/js")
  touch("Tocar v\237deo")
  see("Filme")
  eq(last("/open?"):match("^/open%?u=([^&]*)"), "https%3A%2F%2Fsite.test%2Fjs.mp4", "video created by script")
  send({"key", "backspace"})
  -- direct address and the "play" search
  typed("play site.test/direto.mp4")
  see("Filme", "play opens the player")
  eq(last("/open?"):match("^/open%?u=([^&]*)"), "https%3A%2F%2Fsite.test%2Fdireto.mp4", "direct")
  send({"key", "backspace"})
  see("Tocar v\237deo")
  typed("play gatos")
  see("ok")
  eq(last("/search"), "/search?q=gatos", "play with text becomes a YouTube search")
  for from, to in pairs{["channel/UCBR8-60-B28hp2BmDPdntcQ"] = "/list?c=channel/UCBR8-60-B28hp2BmDPdntcQ", ["@canal.x/videos?a=1"] = "/list?c=@canal.x",
    ["c/nome"] = "/list?c=c/nome", ["user/nome/featured"] = "/list?c=user/nome", ["playlist?list=PL123456789012"] = "/list?p=PL123456789012"} do
    typed("https://www.youtube.com/" .. from)
    see("ok")
    eq(last("/list"), to, from)
  end
  -- SoundCloud: pages of the relay, and a track opens the player
  for _, c in ipairs{{"", "/sc/home"}, {"discover", "/sc/home"}, {"search?q=lo-fi", "/sc/search?q=lo-fi"}, {"search/sounds?q=a%20b&x=1", "/sc/search?q=a%20b"},
    {"Artista", "/sc/list?p=artista"}, {"artista/tracks", "/sc/list?p=artista"}, {"artista/sets/as-boas?si=1", "/sc/list?p=artista/sets/as-boas"}} do
    typed("https://soundcloud.com/" .. c[1])
    see("ok")
    eq(REL[#REL], c[2], "soundcloud " .. c[1])
  end
  typed("sc gatos e")
  see("ok")
  eq(REL[#REL]:match("^/sc/search%?q=gatos.+e$") ~= nil, true, "sc searches: " .. REL[#REL])
  local n = #REL
  typed("https://soundcloud.com/stream")
  see("no network", "an address that is not music opens as a site")
  eq(#REL, n, "not a request to the relay")
  typed("https://m.soundcloud.com/Artista/uma-faixa?si=abc#t=1")
  see("Filme")
  eq(last("/open?"):match("^/open%?(.-)&s="), "sc=artista/uma-faixa", "track")
  send({"key", "backspace"})
  -- a relay from before SoundCloud
  refuse, refusal = "[invalid_request] invalid request", 400
  typed("https://soundcloud.com/artista/uma-faixa")
  see("conhece o SoundCloud", "old relay, track")
  send({"key", "backspace"})
  refuse, refusal = nil, nil
  old = true
  typed("https://soundcloud.com/outro")
  see("conhece o SoundCloud", "old relay, page")
  old = nil
end)

browse(function()
  touch("V\237deo")
  typed("site.test/outro.webm")
  see("Filme", "the home button opens the player")
  send({"key", "backspace"})
  for _ = 1, 3 do send({"mouse_click", 1, 2, 1}) end
  touch("Arquivos")
  see("musica.dfpwm")
  touch("a.txt")
  see("conteudo do arquivo")
  touch("voltar")
  local n = #VOL
  touch("musica.dfpwm")
  see("0:05", "audio do disco")
  for _ = 1, 12 do send({"timer", timers}) end
  eq(#VOL > n, true, "tocou no alto-falante")
  send({"key", "backspace"})
  see("a.txt", "voltou aos arquivos")
  -- page from outside does not reach the disk
  pages["https://mal.test/"] = '<title>Mal</title><p><a href="browser:file:a.txt">ARQ</a><p><a href="browser:arquivos">LISTA</a>'
  typed("mal.test/")
  touch("ARQ")
  eq(find(PC, "conteudo"), nil, "did not read the disk")
  send({"mouse_click", 1, 2, 1})
  touch("LISTA")
  eq(find(PC, "musica"), nil, "did not list the disk: " .. dump())
end)

-- live stream: no time or seek; pause and resume go to the edge
browse(function()
  live = true
  typed("play site.test/canal.m3u8")
  see("Canal", "live player")
  see("ao vivo", "marked")
  local low = PC.rows[PC.h][1]
  eq(low:find("<<", 1, true) or low:find("%d:%d%d"), nil, "no seek and no clock: " .. low)
  local function opens() local n = 0 for _, p in ipairs(REL) do if p:find("^/open") then n = n + 1 end end return n end
  local n = opens()
  send({"key", "right"}, {"key", "left"})
  send({"mouse_click", 1, 7, PC.h}) -- where the seek was: now pauses
  eq(opens(), n, "seeked on the live stream")
  see("pausado")
  send({"key", "space"})
  for _ = 1, 3 do send({"nada"}) end
  eq(opens(), n + 1, "resuming from pause reopens at the edge")
  eq(last("/open?"):match("&t=(%d+)"), "0", "no position")
  send({"key", "backspace"})
  live = nil
end)
-- a part that is late: the player says it is loading and goes on
browse(function()
  typed("play site.test/slow.mp4")
  see("Filme", "player open")
  for _ = 1, 6 do send({"nada"}) end
  hold = true
  rounds = rounds + 100 -- 10 s: past the parts received
  see("carregando", "late part")
  send({"key", "backspace"})
  hold = nil
end)
print = show
print(fails == 0 and "PLAYER OK" or ("PLAYER " .. fails .. " failures"))
