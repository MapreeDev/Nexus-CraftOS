-- fundo por imagem: background: url() vira pedido de imagem no lugar e tamanho certos
dofile("test/env.lua")
colors = {}
local E = assert(loadfile("src/nexus/engine/init.lua"))("src/nexus/engine")
local function run(css, w, h)
  local p = E.parse{html = "<style>body{margin:0}div{width:160px;height:96px;" .. css .. "}</style><div></div>", entities = function(s) return s end, load = function() return {} end}
  local pg, got = E.render(p, {cols = 40, rows = 20}), nil
  local s = E.strip(pg, 1, 10, function(b, W, H, tw, th)
    got = {src = b.src, svg = b.svg, w = W, h = H, tw = tw, th = th, fit = b.s.fit}
    local px = {}
    for i = 1, tw * th do px[i] = 0xFF0000 end
    return {w = tw, h = th, px = px, nw = w or 160, nh = h or 96}
  end)
  return got, s
end
local g, s = run("background:no-repeat center/100% url('a.png'),linear-gradient(transparent,transparent)")
assert(g and g.src == "a.png" and g.w == 160 and g.h == 96 and g.fit == "contain", "shorthand com 100%")
assert(s.bg[4]:sub(5, 5) ~= s.bg[4]:sub(30, 30), "pintou dentro e nao fora")
g = run("background-image:url(\"B.jpg\");background-size:cover")
assert(g.src == "B.jpg" and g.fit == "cover", "cover")
g = run("background:url(x.svg) no-repeat;background-size:16px 24px;background-position:right 0 top 0")
assert(g.w == 16 and g.h == 24, "tamanho fixo")
g = run("background:url(\"data:image/svg+xml,%3Csvg viewBox='0 0 1 1'%3E%3C/svg%3E\") center no-repeat")
assert(g and g.svg == "<svg viewBox='0 0 1 1'></svg>", tostring(g and g.svg))
-- folha de icones (muito maior que a caixa) nao vira miniatura borrada
local _, big = run("background:url(sprite.png) -20px -40px", 900, 900)
assert(big.bg[4]:sub(5, 5) == big.bg[4]:sub(30, 30), "sprite fica de fora")
-- SVG sem background-size usa o width/height dele; um valor so de posicao centra na vertical
g = run("background:url(\"data:image/svg+xml,%3Csvg width='16' height='24' viewBox='0 0 1 1'%3E%3C/svg%3E\") 0 no-repeat")
assert(g.w == 16 and g.h == 24, g.w .. "x" .. g.h)
-- caixa de marcar com opacity:0 (o site desenha a dele): nao aparece, mas recebe o toque
do
  local p = E.parse{html = "<style>body{margin:0}input{opacity:0;width:40px;height:36px}</style><input type=checkbox><p>x</p>", entities = function(s) return s end, load = function() return {} end}
  local st = E.strip(E.render(p, {cols = 40, rows = 20}), 1, 5, function() end)
  assert(st.ctls[1] and st.ctls[1].ghost and st.ctls[1].x2 == 5, "controle invisivel continua clicavel")
  assert(not table.concat(st.text):find("[", 1, true), "sem desenho")
end
assert(not run("background:#fff"), "sem imagem, sem pedido")
-- elemento inline (icone ao lado do link, enfeite atras da palavra) tambem tem fundo
local function inline(css, body)
  local p = E.parse{html = "<style>body{margin:0}p{margin:0}span{" .. css .. "}</style><p>" .. body .. "</p>", entities = function(s) return s end, load = function() return {} end}
  local got
  local st = E.strip(E.render(p, {cols = 40, rows = 20}), 1, 5, function(b, W, H, tw, th) got = {src = b.src, w = W, h = H} return nil end)
  return got, st
end
local g, st = inline("background:url(a.png) no-repeat left center/16px 12px;padding:4px 0 4px 24px;height:90px", "um <span>dois</span> tres")
assert(g and g.src == "a.png" and g.w == 16 and g.h == 12, "inline com fundo pede a imagem")
assert(st.text[1]:find("um    dois tres", 1, true), "o espaco do icone fica antes do texto: " .. st.text[1])
assert(not st.text[2]:find("%S"), "nao muda a altura da linha")
g = inline("background:url(a.png) no-repeat;padding-right:16px", "x <span></span>")
assert(g, "inline vazio so com o espaco do icone")
g, st = inline("background:url(a.png)", ("palavra "):rep(3) .. "<span>" .. ("longa "):rep(12) .. "</span>")
assert(st.text[1]:find("longa", 1, true), "inline longo continua quebrando linha: " .. st.text[1])
print("BGIMG OK")
-- risco claro atras de uma palavra continua claro: nao e um icone que sumiu no fundo
do
  local p = E.parse{html = "<style>body{margin:0;background:#fff}p{margin:0}span{background:url(a.png) 0 0/100% 100%}</style><p><span>palavra</span></p>", entities = function(s) return s end, load = function() return {} end}
  local st = E.strip(E.render(p, {cols = 40, rows = 20}), 1, 1, function(b, W, H, tw, th)
    local px, al = {}, {}
    for i = 1, tw * th do px[i], al[i] = 0xFFF7ED, 1 end
    return {w = tw, h = th, px = px, a = al, exact = true, nw = W, nh = H}
  end)
  for _, v in ipairs(st.palette or st.pal) do local r = math.floor(v / 65536) assert(r > 200 or v == 0, ("escureceu o risco: %06x"):format(v)) end
  print("RISCO OK")
end
-- o enfeite atras de um titulo tem a altura da linha dele, nao a de uma letra
do
  local p = E.parse{html = "<style>body{margin:0}h2{margin:0;font-size:32px;line-height:48px}span{background:url(a.png) 0 70%/100% .86em}</style><h2><span>ola</span></h2>", entities = function(s) return s end, load = function() return {} end}
  local h
  E.strip(E.render(p, {cols = 40, rows = 20}), 1, 4, function(b, W, H) h = {W, H} end)
  assert(h and h[2] > 24 and h[2] < 30, "altura do risco: " .. tostring(h and h[2]))
  print("LINHA OK")
end
