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
local M = {V = V, C = C, D = D}
-- janela e tamanho da letra em px de CSS; o zoom divide os dois (164 letras a 150% = 875 px)
function M.viewport(cols, rows, zoom)
  V.zoom, V.cw, V.ch = zoom, 8 / zoom, 12 / zoom
  V.vw, V.vh = math.floor(cols * V.cw + 0.5), math.floor(rows * V.ch + 0.5)
  L.scale()
  P.scale()
end
M.viewport(51, 19, 1)
-- o tick cede a vez, e outra tela pode mudar o zoom no meio da montagem
local ticker -- montagem calada (sem tick) herda o ultimo, como o layout ja fazia
local function held(tick, cols, rows, zoom)
  ticker = tick or ticker
  local t = ticker
  return t and function(k) t(k) if V.zoom ~= zoom then M.viewport(cols, rows, zoom) end end
end
local snapshot

function M.parse(o)
  local st = o.status or function() end
  st("lendo HTML")
  local p = {}
  p.root, p.sheets, p.title, p.classes, p.ids = D.parse(o.html, o.entities, o.tick, o.js)
  p.tags = {html = true, body = true}
  local function walk(n) for _, c in ipairs(n.children) do if c.tag then p.tags[c.tag] = true if c.tag ~= "svg" then walk(c) end if c.shadow then walk(c.shadow) end end end end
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
        if c.stale then D.redraw(c) end
        if c.tag ~= "svg" then walk(c) end
        if c.shadow then walk(c.shadow) end
      end
    end
  end
  walk(p.root)
  p.classes, p.ids, p.tags = classes, ids, tags
end
-- as folhas de cada arvore de sombra, uma vez por texto diferente
local function shadowSheets(bk, root)
  local added = {}
  local function sheet(n, out)
    if n.text then out[#out + 1] = n.text end
    if n.code then out[#out + 1] = n.code end
    for _, c in ipairs(n.children or {}) do sheet(c, out) end
  end
  local function walk(n, out)
    for _, c in ipairs(n.children) do
      if c.tag == "style" and out then sheet(c, out)
      elseif c.tag and c.tag ~= "svg" then
        if c.shadow then
          local css = {}
          walk(c.shadow, css)
          local sk = table.concat(css, "\n")
          c.shadow.sk = sk
          if not added[sk] then added[sk] = true C.add(bk, sk, false, sk) end
        end
        walk(c, out)
      end
    end
  end
  walk(root)
end
-- a cascata ja lida vale enquanto as folhas e tudo o que as regras usam continuam la
-- (remontar depois de um script nao rele megas de CSS; a janela faz parte da chave)
local function fresh(c, p)
  if not c or #c.css ~= #p.sheets then return false end
  for i, s in ipairs(p.sheets) do if c.css[i] ~= s.css then return false end end
  for _, k in ipairs{"classes", "ids", "tags"} do
    for w in pairs(p[k]) do if not c.bk.used[k][w] then return false end end
  end
  return true
end
local function book(p, key, tick, st)
  local c = p.books and p.books[key]
  if fresh(c, p) then
    local bk = c.bk
    bk.tick, bk.stack, bk.on, bk.anc = tick or function() end, {}, {}, {{}, {}, {}}
    return bk
  end
  st("lendo CSS")
  local bk = C.book({classes = p.classes, ids = p.ids, tags = p.tags}, tick, p.hot)
  C.add(bk, UA, true)
  local css = {}
  for i, s in ipairs(p.sheets) do
    css[i] = s.css
    if C.media(s.media) then C.add(bk, s.css) end
  end
  bk.scoped = p.root.scoped
  if bk.scoped then shadowSheets(bk, p.root) return bk end -- as folhas das sombras vivem na arvore
  -- computador e monitor: duas janelas; com mais (outro zoom), recomeca
  if not p.books or p.nbooks >= 2 then p.books, p.nbooks = {}, 0 end
  if not p.books[key] then p.nbooks = p.nbooks + 1 end
  p.books[key] = {bk = bk, css = css}
  return bk
end
function M.render(p, o)
  local st = o.status or function() end
  local zoom = o.zoom or 1
  M.viewport(o.cols, o.rows, zoom)
  local tick = held(o.tick, o.cols, o.rows, zoom)
  V.reset()
  p.hot = p.hot or {}
  local bk = book(p, o.cols .. "|" .. o.rows .. "|" .. zoom, tick, st)
  st("montando caixas")
  if bk.dyn then
    if bk.dyn.checked or bk.dyn["placeholder-shown"] or bk.dyn.invalid then snapshot(p) end -- antes de montar
    if p.fragment and not p.target then -- o #id do endereco vira :target
      local function find(n)
        for _, c in ipairs(n.children) do
          if c.tag then
            if c.attrs.id == p.fragment then return c end
            local r = find(c)
            if r then return r end
          end
        end
      end
      p.target = find(p.root)
      if p.target then M.state(p, {}, {target = p.target}) end
    end
  end
  local boxes = L.build(p.root, bk, tick)
  local fr = L.run(boxes, o.cols * V.cw, tick)
  local pg = {fr = fr, w = o.cols, zoom = zoom, rows = o.rows, h = P.measure(fr), title = p.title, rules = bk.count, seen = bk.seen}
  if bk.dyn then
    pg.bk, pg.boxes, pg.p = bk, boxes, p
  end
  return pg
end

-- ===== estados =====
function snapshot(p)
  local out = {}
  local function walk(n)
    for _, c in ipairs(n.children) do
      if c.tag then
        if c.tag == "input" or c.tag == "textarea" or c.tag == "option" then
          out[#out + 1], c.uck, c.uev = c, C.checkedNow(c), C.emptyNow(c)
        end
        if c.tag ~= "svg" then walk(c) end
      end
    end
  end
  walk(p.root)
  p.controls = out
end
local function flags(p, want)
  local set = {}
  local function mark(n, name, up)
    while n and n.attrs and n ~= p.root do
      set[n] = set[n] or {}
      set[n][name] = true
      if not up then return end
      n = n.parent
    end
  end
  mark(want.hover, "hover", true)
  mark(want.active, "active", true)
  mark(want.focus, "focus")
  mark(want.focus, "focus-within", true)
  if want.visible then mark(want.focus, "focus-visible") end
  mark(want.target, "target")
  return set
end
-- o que mudou desde o ultimo desenho: {no, estado}
local function changes(p, set)
  local out, old = {}, p.marked or {}
  for n, t in pairs(old) do for s in pairs(t) do if not (set[n] and set[n][s]) then out[#out + 1] = {n, s} end end end
  for n, t in pairs(set) do for s in pairs(t) do if not (old[n] and old[n][s]) then out[#out + 1] = {n, s} end end end
  for _, n in ipairs(p.controls or {}) do
    if n.uck ~= C.checkedNow(n) then out[#out + 1] = {n, "checked"} out[#out + 1] = {n, "invalid"} end
    if n.uev ~= C.emptyNow(n) then out[#out + 1] = {n, "placeholder-shown"} out[#out + 1] = {n, "invalid"} end
  end
  return out
end
local function apply(p, set)
  for n in pairs(p.marked or {}) do n.ust = nil end
  for k in pairs(p.hot) do p.hot[k] = nil end
  for n, t in pairs(set) do n.ust = t for s in pairs(t) do p.hot[s] = true end end
  p.marked = set
  for _, n in ipairs(p.controls or {}) do n.uck, n.uev = C.checkedNow(n), C.emptyNow(n) end
end
local function number(n)
  local sib = {}
  for _, c in ipairs(n.children) do if c.tag then sib[#sib + 1] = c c.sib, c.idx, c.parent = sib, #sib, n end end
  return sib
end
-- estilo (e o de ::before/::after) de cada elemento sob as raizes
local function styles(pg, roots)
  local bk, top, out = pg.bk, pg.p.root, {}
  bk.stack, bk.on, bk.anc = {}, {}, {{}, {}, {}}
  M.viewport(pg.w, pg.rows, pg.zoom)
  local function above(n)
    if n.host then return above(n.host) end
    if n == top or not n.parent then return bk.base, {} end
    number(n.parent)
    return C.compute(bk, n, above(n.parent))
  end
  local function walk(n, pd, pv)
    local d, v = C.compute(bk, n, pd, pv)
    out[n] = {d, bk.pe.before and C.compute(bk, n, d, v, "before") or false, bk.pe.after and C.compute(bk, n, d, v, "after") or false}
    if d.display ~= "none" and n.tag ~= "svg" then
      for _, c in ipairs(number(n)) do walk(c, d, v) end
      if n.shadow then for _, c in ipairs(number(n.shadow)) do walk(c, d, v) end end
    end
  end
  local function covered(r)
    local n = r.parent
    while n do if roots[n] then return true end n = n.parent end
  end
  for r in pairs(roots) do
    if covered(r) then -- um ancestral ja anda por ele
    elseif r == top or not r.parent then for _, c in ipairs(number(r)) do walk(c, bk.base, {}) end
    else number(r.parent) walk(r, above(r.parent)) end
  end
  return out
end
-- so mudam a tinta; o resto muda tamanho ou lugar
local PAINT = {color = true, visibility = true, ["background-color"] = true, ["-webkit-text-fill-color"] = true,
  ["border-top-color"] = true, ["border-right-color"] = true, ["border-bottom-color"] = true, ["border-left-color"] = true,
  ["text-decoration-line"] = true}
local TINT = {"color", "bg", "grad", "bc1", "bc2", "bc3", "bc4", "hid", "deco"}
local function compare(a, b)
  local tint, size = false, false
  if a == b then return tint, size end
  local function key(k)
    if a[k] == b[k] then return end
    if PAINT[k] or k == "background-image" and not tostring(a[k]):find("url(", 1, true) and not tostring(b[k]):find("url(", 1, true) then tint = true
    else size = true end
  end
  for k in pairs(a) do key(k) end
  for k in pairs(b) do if a[k] == nil then key(k) end end
  return tint, size
end
local function hidden(d) return d.display == "none" and 1 or d.visibility == "hidden" and 2 or tonumber(d.opacity) == 0 and 3 end
-- troca a tinta das caixas sem remontar (o estilo pode ser dividido: copia antes)
local function repaint(boxes, tints)
  local function tint(b, d)
      local old, t, new = b.s, L.typed(d), {}
      for k, v in pairs(old) do new[k] = v end
      for _, k in ipairs(TINT) do new[k] = t[k] end
      b.s = new
      for _, k in ipairs(b.kids or {}) do
        if k.text then
          local mt = getmetatable(k.s)
          if new.out == "inline" and new.bg ~= old.bg then k.s = setmetatable({tbg = new.bg}, {__index = new})
          elseif k.s == old then k.s = new
          elseif mt and mt.__index == old then k.s = setmetatable({tbg = new.bg or rawget(k.s, "tbg")}, {__index = new}) end
        end
      end
  end
  local function walk(b)
    local d = b.n and tints[b.n]
    if d then
      tint(b, d[1])
      -- as caixas de ::before/::after do mesmo elemento
      for _, k in ipairs(b.kids or {}) do if k.pe and d[k.pe == "before" and 2 or 3] then tint(k, d[k.pe == "before" and 2 or 3]) end end
    end
    for _, k in ipairs(b.kids or {}) do if k.kids then walk(k) end end
  end
  walk(boxes)
end
-- aplica want = {hover=, active=, focus=, visible=, target=} a pagina p e as suas montagens pgs
-- devolve as montagens que mudaram, se algo escondido apareceu e se o foco ganhou estilo do site
function M.state(p, pgs, want, tick)
  local dirty, revealed, styled = {}, false, false
  if not p.hot then return dirty, revealed, styled end
  local set = flags(p, want)
  local list = changes(p, set)
  if #list == 0 then return dirty, revealed, styled end
  local todo = {}
  for _, pg in ipairs(pgs) do
    local roots = {}
    for _, c in ipairs(pg.bk and list or {}) do
      local n = c[1]
      for _, e in ipairs(pg.bk.dyn[c[2]] or {}) do
        -- ja dentro do alcance: nem compara
        if (e.has or e.sib or not roots[n]) and M.C.hits(n, e) then
          if e.has then roots[p.root] = true
          elseif e.sib and n.parent then
            local sib = number(n.parent) -- o elemento e os irmaos depois dele
            for i = n.idx, #sib do roots[sib[i]] = true end
          else roots[n] = true end
        end
      end
    end
    if next(roots) then todo[#todo + 1] = {pg = pg, roots = roots, old = styles(pg, roots)} end
  end
  apply(p, set)
  for _, q in ipairs(todo) do
    local pg, tints, tint, size = q.pg, {}, false, false
    for n, b in pairs(styles(pg, q.roots)) do
      local a = q.old[n]
      if a then
        for k = 1, 3 do
          if a[k] ~= b[k] then
            local t, s = compare(a[k] or {}, b[k] or {})
            -- contents nao tem caixa; um ::before que surge ou some muda o tamanho
            if k == 1 and a[1].display == "contents" or k > 1 and not (a[k] and b[k]) then s = s or t end
            if t then tint, tints[n] = true, b end
            size = size or s
          end
        end
        if hidden(a[1]) and not hidden(b[1]) then revealed = true end
      end
    end
    if size then
      M.viewport(pg.w, pg.rows, pg.zoom)
      V.reset()
      local t = held(tick, pg.w, pg.rows, pg.zoom)
      pg.boxes = L.build(p.root, pg.bk, t)
      pg.fr = L.run(pg.boxes, pg.w * V.cw, t)
      pg.h = P.measure(pg.fr)
    elseif tint then repaint(pg.boxes, tints) end
    if size or tint then
      pg.strip = nil
      dirty[#dirty + 1] = pg
      styled = true
    end
  end
  return dirty, revealed, styled
end
-- desenha as linhas a..b da pagina
function M.strip(pg, a, b, getimg, va, vb)
  M.viewport(pg.w, pg.rows, pg.zoom)
  return P.quantize(P.paint(pg.fr, pg.w, a, b, getimg), va, vb)
end
M.I = use("image")
M.W = use("webp", dir)
M.resample, M.show = P.resample, V.show
M.S = use("svg", V, D)
-- bytes -> imagem no tamanho pedido
function M.decode(s, w, h, tw, th, color, tick)
  local k = M.I.kind(s)
  if k == "svg" then
    local im, err = M.S.draw(s, w, h, tw, th, color, tick)
    -- o tamanho proprio do SVG vale como o de uma foto
    local root = im and s:match("<svg[^>]*>")
    local nw, nh = (root or ""):match('%swidth="([%d%.]+)"'), (root or ""):match('%sheight="([%d%.]+)"')
    if nw and nh then im.nw, im.nh = math.floor(nw + 0.5), math.floor(nh + 0.5) end
    return im, err
  end
  if not k then return nil, "formato" end
  if k == "webp" then return M.W(s, tick, tw) end
  return M.I[k](s, tick, tw)
end
return M
