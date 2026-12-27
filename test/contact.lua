-- formulario de contato (neotrip /pricing): enfeite sobre o texto, borda do campo e linhas feitas com gap
colors = {}
local E = assert(loadfile("src/nexus/engine/init.lua"))("src/nexus/engine")
local function run(css, html, cols, rows, color)
  local p = E.parse{html = "<style>body{margin:0}" .. css .. "</style>" .. html, entities = function(s) return s end, load = function() return {} end}
  return E.strip(E.render(p, {cols = cols, rows = rows}), 1, rows, function(b, w, h, tw, th)
    local px, a = {}, {}
    for i = 1, tw * th do px[i], a[i] = color, 1 end
    return {w = tw, h = th, px = px, a = a}
  end)
end
-- 1. risco decorativo atras do titulo: guarda a cor dele e nao apaga texto
local s = run("body{background:#1a382e;color:#fff}img{position:absolute;top:12px;left:0;width:240px;height:36px}p{margin:0}",
  "<div style='position:relative'><img src=a.svg alt=''><p>um</p><p>dois</p><p>tres</p></div>", 40, 6, 0x1E4739)
assert(s.text[2]:find("dois") and s.text[3]:find("tres"), "falhou: o enfeite apagou o texto")
local i = tonumber(s.bg[2]:sub(20, 20), 16)
local c = s.pal[i + 1] or s.pal[i]
local r = type(c) == "number" and math.floor(c / 65536) or c[1]
assert(r < 0x60, "falhou: o enfeite foi clareado")
-- 2. linhas de 1px entre as celulas da grade, feitas com o fundo do pai
s = run("dl{display:grid;grid-template-columns:1fr 1fr;gap:1px;border:1px solid #aaa;background:#aaa;margin:12px 16px}dl div{background:#fff;padding:12px}",
  "<dl><div>um</div><div>dois</div><div>tres</div><div>quatro</div></dl>", 40, 9)
local rows = 0
for y = 1, 9 do if s.text[y]:sub(6, 14):find("^[\128-\159]+$") then rows = rows + 1 end end
assert(rows >= 2, "falhou: faltam as linhas da grade: " .. rows)
local _, bars = s.text[3]:gsub("[\128-\159]", "")
assert(bars >= 3, "falhou: faltam as colunas da grade: " .. bars)
-- espaco duro num titulo nao derruba a letra grande
s = run("h1{font-size:40px;margin:0}", "<h1>ab\160cd</h1>", 40, 5)
assert(not table.concat(s.text):find("ab", 1, true), "falhou: titulo com espaco duro saiu em letra pequena")
-- 3. campo alto: a borda fecha em cima e embaixo, no navegador de verdade
dofile("test/sim.lua")
local page = "<title>f</title><style>body{margin:0;background:#fff}input{height:60px;width:240px;border:1px solid #888;padding:12px 16px;box-sizing:border-box}</style><input placeholder=nome>"
http.get = function() return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return page end, getResponseCode = function() return 200 end, close = function() end} end
MON = nil MONS.right = nil PC.w, PC.h = 50, 12
function IDLE()
  local at
  for y = 1, 12 do if PC.rows[y] and PC.rows[y][1]:find("nome", 1, true) then at = y end end
  assert(at, "falhou: sem campo")
  assert(PC.rows[2][1]:find("\131\131\131\131"), "falhou: campo sem borda em cima")
  assert(PC.rows[6][1]:find("\143\143\143\143"), "falhou: campo sem borda embaixo")
  print("CONTACT OK")
end
assert(loadfile("/nexus/web.lua"))("https://t.test/")
