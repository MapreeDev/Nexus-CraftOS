-- achar o video da pagina (sem navegador): <video>, og:video, JSON-LD, iframes e endereco direto
dofile("test/env.lua")
bit32 = bit32 or {}
local W = dofile("src/nexus/webnet.lua")
local M = assert(loadfile("src/nexus/media.lua"))(W, assert(loadfile("src/nexus/i18n.lua"))("src/nexus").t)
local fails = 0
local function eq(a, b, m) if a ~= b then fails = fails + 1 print("FALHOU " .. m .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end end
local PAGE = "https://site.test/ver/1"

eq(W.isMedia("https://a.com/x/filme.MP4?t=1"), true, "mp4")
eq(W.isMedia("https://a.com/lista.m3u8"), true, "m3u8")
eq(W.isMedia("https://a.com/pagina.html?x=.mp4"), false, "consulta nao conta")
eq(W.isMedia("https://site.mov"), false, "dominio nao e extensao")

local f = M.scan([[<video controls poster="/capa.jpg"><source src="f.webm" type="video/webm"><source src="f.mp4?a=1&amp;b=2" type="video/mp4"></video>]], PAGE)
eq(f.media[1].url, "https://site.test/ver/f.mp4?a=1&b=2", "source: mp4 antes de webm")
eq(f.media[1].poster, "https://site.test/capa.jpg", "poster")
f = M.scan([[<VIDEO SRC='//cdn.test/v.m3u8'></VIDEO>]], PAGE)
eq(f.media[1] and f.media[1].url, "https://cdn.test/v.m3u8", "maiusculas e aspas simples")
f = M.scan([[<video src="blob:https://site.test/1"></video><video src="data:video/mp4;base64,AA"></video>]], PAGE)
eq(#f.media, 0, "blob e data nao servem")
f = M.scan([[<!-- <video src=x.mp4> --><script>var s = '<video src="y.mp4">'</script><p>]], PAGE)
eq(#f.media, 0, "comentario e script")
f = M.scan([[<meta property="og:video:url" content="https://cdn.test/og.mp4"><meta property="og:image" content="/og.png">]], PAGE)
eq(f.media[1] and f.media[1].url, "https://cdn.test/og.mp4", "og:video:url")
eq(f.media[1] and f.media[1].poster, "https://site.test/og.png", "og:image vira capa")
f = M.scan([[<meta property="og:video" content="https://p.test/embed/9"><meta property="og:video:type" content="text/html">]], PAGE)
eq(#f.media, 0, "og:video de pagina nao e arquivo")
eq(f.frames[1], "https://p.test/embed/9", "og:video de pagina vira player")
f = M.scan([[<script type="application/ld+json">{"@type":"VideoObject","contentUrl":"https:\/\/cdn.test\/ld.mp4","thumbnailUrl":["https://cdn.test/t.jpg"]}</script>]], PAGE)
eq(f.media[1] and f.media[1].url, "https://cdn.test/ld.mp4", "JSON-LD")
eq(f.media[1] and f.media[1].poster, "https://cdn.test/t.jpg", "miniatura do JSON-LD")
f = M.scan([[<iframe src="https://ads.test/b" width="1" height="1"></iframe><iframe src="https://anuncio.test/x"></iframe>
<iframe src="/player?id=2" allowfullscreen></iframe><iframe data-src="https://v.test/embed/3"></iframe>]], PAGE)
eq(table.concat(f.frames, " "), "https://site.test/player?id=2 https://v.test/embed/3", "so iframes com cara de player")

-- DASH: the relay plays it, so .mpd addresses and dash sources count
eq(W.isMedia("https://a.com/v/manifest.mpd?k=1"), true, "mpd is media")
f = M.scan([[<video><source src="m.mpd" type="application/dash+xml"></video>]], PAGE)
eq(f.media[1] and f.media[1].url, "https://site.test/ver/m.mpd", "dash source")
f = M.scan([[<video><source src="a.webm" type="video/webm"><source src="stream?id=1" type="application/dash+xml"></video>]], PAGE)
eq(f.media[1] and f.media[1].url, "https://site.test/ver/stream?id=1", "dash before webm")

-- siga o iframe ate dois niveis, com o Referer de cada pagina
local web, asked, posted = {}, {}, nil
W.get = function(u, post, referer)
  asked[#asked + 1], posted = u .. " <- " .. tostring(referer), post or posted
  if not web[u] then return "nada", "text/html", 404, u end
  return web[u], "text/html", 200, u
end
local function yt(u) return u:match("youtube%.com/embed/([%w_%-]+)") end
web["https://p1.test/embed"] = [[<iframe src="https://p2.test/player" allowfullscreen></iframe>]]
web["https://p2.test/player"] = [[<video><source src="/m/filme.m3u8"></video>]]
local r = M.resolve({frame = "https://p1.test/embed"}, PAGE, yt)
eq(r and r.url, "https://p2.test/m/filme.m3u8", "dois niveis")
eq(r and r.ref, "https://p2.test/player", "referer do video e o player")
eq(asked[1], "https://p1.test/embed <- " .. PAGE, "referer do primeiro")
eq(asked[2], "https://p2.test/player <- https://p1.test/embed", "referer do segundo")
web["https://p2.test/player"] = [[<iframe src="https://p3.test/player"></iframe>]]
web["https://p3.test/player"] = [[<video src=a.mp4></video>]]
local none, why = M.resolve({frame = "https://p1.test/embed"}, PAGE, yt)
eq(none, nil, "tres niveis e demais")
eq(type(why) == "string" and why:find("script") ~= nil, true, "motivo: " .. tostring(why))
none, why = M.resolve({frame = "https://fora.test/embed"}, PAGE, yt)
eq(why and why:find("404") ~= nil, true, "motivo do erro do site: " .. tostring(why))
-- ha sites que amarram o endereco do video a quem o pediu: o relay se apresenta igual ao navegador
local function agent(path) local h = assert(io.open(path)) local s = h:read("*a") h:close() return s:match("Mozilla/5%.0 %(compatible; [^)]+%)") end
eq(agent("relay/src/core/dev/mapree/nexusrelay/Net.java"), agent("src/nexus/webnet.lua"), "mesma identificacao no navegador e no relay")
-- player do Blogger: a pagina so traz script; o endereco vem do mesmo pedido que o player faz
local RPC = "https://www.blogger.com/_/BloggerVideoPlayerUi/data/batchexecute?rpcids=WcwnYd&rt=c"
web[RPC] = [==[)]}'

99
[["wrb.fr","WcwnYd","[1,null,[[\"https://rr2.googlevideo.com/videoplayback?expire\\u003d17,\\u0026itag\\u003d18\",[18]],[\"https://rr2.googlevideo.com/videoplayback?itag\\u003d22\",[22]]]]",null]]
]==]
r = M.resolve({frame = "https://www.blogger.com/video.g?token=AD6v_-x"}, PAGE, yt)
eq(r and r.url, "https://rr2.googlevideo.com/videoplayback?expire=17,&itag=18", "blogger")
eq(posted, "f.req=" .. W.urlencode('[[["WcwnYd","[\\"AD6v_-x\\",\\"\\",0]",null,"generic"]]]'), "pedido do blogger")
web[RPC] = "[[\"wrb.fr\",\"WcwnYd\",null]]"
none, why = M.resolve({frame = "https://www.blogger.com/video.g?token=x"}, PAGE, yt)
eq(why and why:find("Blogger") ~= nil, true, "motivo do blogger: " .. tostring(why))
eq(M.resolve({frame = "https://www.youtube.com/embed/abcdefghijk"}, PAGE, yt).id, "abcdefghijk", "youtube pelo caminho de sempre")
eq(M.resolve({url = "https://cdn.test/a.mp4"}, PAGE, yt).ref, PAGE, "video da propria pagina")

-- no DOM: o que o script criou, e o video decorativo fica de fora
local function el(tag, attrs, ...) return {tag = tag, attrs = attrs, children = {...}} end
local frame = el("iframe", {src = "https://v.test/embed/4"})
frame.ghost = true
local root = el("html", {},
  el("video", {autoplay = "", loop = "", muted = "", src = "fundo.mp4"}),
  el("video", {src = "novo.mp4", poster = "c.png"}),
  el("video", {}, el("source", {src = "outro.webm"})),
  frame)
local p = M.page("<p>nada", PAGE)
p:update(root)
eq(#p.items, 3, "itens")
eq(p.items[1].url, "https://site.test/ver/novo.mp4", "video do script")
eq(p.items[2].url, "https://site.test/ver/outro.webm", "source do script")
eq(p.items[3].frame, "https://v.test/embed/4", "iframe do script")
eq(frame.ghost, nil, "o iframe de player passa a ocupar lugar")
p = M.page([[<meta property="og:video" content="https://cdn.test/og.mp4"><video class=js></video>]], PAGE)
p:update(el("html", {}, el("video", {})))
eq(p:first() and p:first().url, "https://cdn.test/og.mp4", "player sem src usa o que a pagina declara")
p:update(el("html", {}))
eq(p:first() and p:first().url, "https://cdn.test/og.mp4", "sem elemento: botao solto")

-- addresses the page itself asked for (fetch/XHR)
local pg = {}
eq(M.saw(pg, "https://cdn.test/ad.mp4", PAGE), true, "new address")
eq(M.saw(pg, "https://cdn.test/ad.mp4", PAGE), nil, "same address again")
M.saw(pg, "https://cdn.test/live/master.m3u8?t=1", PAGE)
M.saw(pg, "https://cdn.test/live/v1.m3u8", PAGE)
pg.media:update(el("html", {}))
eq(pg.media:first() and pg.media:first().url, "https://cdn.test/live/master.m3u8?t=1", "loose button: the first playlist wins over mp4")
pg.media:update(el("html", {}, el("video", {src = "blob:https://site.test/1"})))
eq(pg.media:first() and pg.media:first().url, "https://cdn.test/live/master.m3u8?t=1", "video fed by the script")
pg.media:update(el("html", {}, el("video", {src = "own.mp4"})))
eq(pg.media:first().url, "https://site.test/ver/own.mp4", "the element's own src comes first")
for i = 1, 20 do M.saw(pg, "https://cdn.test/" .. i .. ".mp4", PAGE) end
eq(#pg.media.seen, 8, "bounded")

-- players built by script
web["https://p4.test/player"] = [[<div id=p></div><script>jwplayer("p").setup({file:"https:\/\/cdn.test\/hls\/a.m3u8?k=1"})</script>]]
local r4 = M.resolve({frame = "https://p4.test/player"}, PAGE, yt)
eq(r4 and r4.url, "https://cdn.test/hls/a.m3u8?k=1", "address written in the player's script")
eq(r4 and r4.ref, "https://p4.test/player", "its referer")
web["https://p4.test/player"] = [[<script>var src = '/v/b.mpd'; start(src)</script>]]
r4 = M.resolve({frame = "https://p4.test/player"}, PAGE, yt)
eq(r4 and r4.url, "https://p4.test/v/b.mpd", "relative address in a script")
web["https://p4.test/player"] = [[<script src="/app.js"></script><p>".mp4" "video/mp4"]]
r4 = M.resolve({frame = "https://p4.test/player"}, PAGE, yt)
eq(r4 and r4.open, "https://p4.test/player", "nothing written: open the player page so its scripts run")
eq(r4 and r4.ref, PAGE, "with the embedding page as referer")

print(fails == 0 and "MEDIA OK" or ("MEDIA " .. fails .. " falhas"))
