-- motor: HTML + CSS -> pagina pronta para blit
-- render{html=, cols=, rows=, entities=fn, load=fn(href)->css|nil, tick=fn, status=fn}
local dir = ...
local function use(name, ...)
  local f = assert(loadfile(dir .. "/" .. name .. ".lua", nil, _ENV or getfenv()))
  return f(...)
end
local V = use("value")
local D = use("dom")
local C = use("css")(V)
local L = use("layout")(V, C)
local P = use("paint")(V)
local UA = use("ua")
local M = {V = V, C = C}

function M.parse(o)
  local st = o.status or function() end
  st("lendo HTML")
  local p = {}
  p.root, p.sheets, p.title, p.classes, p.ids = D.parse(o.html, o.entities, o.tick, o.js)
  p.tags = {html = true, body = true}
  local function walk(n) for _, c in ipairs(n.children) do if c.tag then p.tags[c.tag] = true walk(c) end end end
  walk(p.root)
  local want = {}
  for _, s in ipairs(p.sheets) do if s.href then want[#want + 1] = s.href end end
  if #want > 0 then
    st("baixando CSS")
    local got = o.load(want)
    for _, s in ipairs(p.sheets) do if s.href then s.css = got[s.href] or "" end end
  end
  return p
end
-- HTML solto (innerHTML), com os atributos on*
function M.fragment(html, ent) return (D.parse(html, ent, nil, true)) end
-- o que as regras de CSS podem usar, refeito depois que o script mexe na pagina
function M.rescan(p)
  local classes, ids, tags = {}, {}, {html = true, body = true}
  local function walk(n)
    for _, c in ipairs(n.children) do
      if c.tag then
        tags[c.tag] = true
        if c.attrs.id then ids[c.attrs.id] = true end
        for w in pairs(c.cls or {}) do classes[w] = true end
        walk(c)
      end
    end
  end
  walk(p.root)
  p.classes, p.ids, p.tags = classes, ids, tags
end
function M.render(p, o)
  local st = o.status or function() end
  V.vw, V.vh = o.cols * 8, o.rows * 12
  V.reset()
  st("lendo CSS")
  local bk = C.book({classes = p.classes, ids = p.ids, tags = p.tags}, o.tick)
  C.add(bk, UA, true)
  for _, s in ipairs(p.sheets) do if C.media(s.media) then C.add(bk, s.css) end end
  st("montando caixas")
  local boxes = L.build(p.root, bk, o.tick)
  local fr = L.run(boxes, o.cols * 8, o.tick)
  return {fr = fr, w = o.cols, h = P.measure(fr), title = p.title, rules = bk.count, seen = bk.seen}
end
-- desenha as linhas a..b da pagina
function M.strip(pg, a, b, getimg, va, vb) return P.quantize(P.paint(pg.fr, pg.w, a, b, getimg), va, vb) end
M.I = use("image")
M.W = use("webp", dir)
M.resample = P.resample
M.S = use("svg", V, D)
-- bytes -> imagem no tamanho pedido
function M.decode(s, w, h, tw, th, color, tick)
  local k = M.I.kind(s)
  if k == "svg" then return M.S.draw(s, w, h, tw, th, color, tick) end
  if not k then return nil, "formato" end
  if k == "webp" then return M.W(s, tick, tw) end
  return M.I[k](s, tick, tw)
end
return M
