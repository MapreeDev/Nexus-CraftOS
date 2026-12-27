-- incremental repaint = rebuild from scratch, cell by cell and colour by colour, after random mutations
-- usage: incremental.lua [cases] [first seed]   (CSS=name runs only one sheet)
dofile("test/env.lua")
colors = {}
local E = assert(loadfile("src/nexus/engine/init.lua"))("src/nexus/engine")
local CASES, FIRST = tonumber(arg and arg[1]) or 120, tonumber(arg and arg[2]) or 1

-- own generator: the same seed gives the same result on any machine
local seed = 1
local function rnd(n) seed = (seed * 16807) % 2147483647 return seed % n + 1 end
local function pick(t) return t[rnd(#t)] end

local BASE = "body{margin:0;background:#fff;color:#111}ul,p{margin:0;padding:0}.a{color:#c00}.b{background:#cde}.c{font-weight:bold;padding:0 8px}"
  .. ".d{display:none}.e{width:50%}.f{border:1px solid #070}[data-x=\"1\"]{color:#909}.g span{color:#06c}.h{height:36px;overflow:hidden}"
local SHEETS = {
  plain = "",
  flex = ".w{display:flex;gap:8px}.w>*{flex:1}.x{display:flex;flex-direction:column}.y{align-items:center;justify-content:space-between;flex-wrap:wrap}",
  grid = ".w{display:grid;grid-template-columns:1fr 1fr;gap:4px}.x{display:grid;grid-template-columns:auto 80px}.y{background:#eee}",
  table = ".w{display:table;border-collapse:collapse}.x{display:table-row}.y{display:table-cell;border:1px solid #333}",
  float = ".w{float:left;width:30%}.x{float:right}.y{clear:both}",
  absolute = ".w{position:relative;min-height:24px}.x{position:absolute;right:0;top:0;background:#fd0}.y{position:fixed;bottom:0;left:0}.i{position:relative;left:8px;z-index:2}",
  inline = ".w{display:inline}.x{display:inline-block;background:#dd9}.y{display:inline;background:#f99;position:relative}a{text-decoration:underline}",
  sibling = ".w+.x{color:#080}.x~.y{background:#fcf}li:nth-child(2n){background:#eef}p:first-child{text-align:center}div:empty{height:12px;background:#000}.y:last-child{color:#f00}.w + .x span{color:#840}",
  has = ".w:has(.a){background:#ffc}.x:has(>span){border:1px solid #00f}",
  hasup = "div:has(> .a) p{color:#290}",
  vars = ":root{--k:#c00}.w{--k:#00c}.x{--k:#0a0;--p:16px}.y{color:var(--k);padding-left:var(--p,0)}.i .y{--k:#f0f}",
  state = "li:hover{background:#fed}a:hover span{color:#f00}.w:hover .y{display:none}p:hover{padding-left:16px}a:focus{outline:2px solid #00f}.x:focus-within{background:#dfd}",
  scale = ".w{transform:scale(.5);background:#fd0}.x{scale:1.5;transform-origin:0 0}.y{transform:scale(.9)}.b{height:48px;width:80px}",
  image = "img{width:120px;height:96px}.w>img{opacity:.6}.x{position:relative}.x>img{position:absolute;left:24px;top:12px}.y img{border-radius:50%}.i img{width:40px;height:24px}",
  shadow = ".w{background:#ffc}.x>span{color:#080}",
  media = "@media (max-width:300px){.w{display:none}.x{color:#088}}@container (min-width:100px){.y{color:#a50}}.w{container-type:inline-size;width:60%}",
}
local CLASSES = {"a", "b", "c", "d", "e", "f", "g", "h", "i", "w", "x", "y"}
local TAGS = {"div", "div", "div", "span", "p", "ul", "li", "a", "button", "input", "table", "tr", "td", "h2", "img", "label"}
local WORDS = {"sol", "lua", "mar", "vento", "pedra", "rio", "um texto bem mais comprido para quebrar a linha", "x", "", "  ", "42"}

local function element(tag, attrs)
  local n = {tag = tag, attrs = attrs or {}, children = {}}
  if n.attrs.class then n.cls = {} for w in n.attrs.class:gmatch("%S+") do n.cls[w] = true end end
  return n
end
local function add(p, c, at) c.parent = p table.insert(p.children, at or #p.children + 1, c) end
local function classes() local t = {} for _ = 1, rnd(3) - 1 do t[#t + 1] = pick(CLASSES) end return #t > 0 and table.concat(t, " ") or nil end
local function gen(depth)
  if depth > 3 or rnd(4) == 1 then return {text = pick(WORDS)} end
  local tag = pick(TAGS)
  local a = {class = classes()}
  if tag == "a" then a.href = "/x" end
  if tag == "img" then a.width, a.height, a.alt, a.src = "40", "24", "foto", pick{"a.png", "b.png", "c.svg"} end
  if tag == "input" then a.type, a.value = pick{"text", "checkbox", "submit"}, pick{"", "ok"} end
  local n = element(tag, a)
  if tag ~= "img" and tag ~= "input" then for _ = 1, rnd(4) - 1 do add(n, gen(depth + 1)) end end
  return n
end
local function all(root)
  local els, texts = {}, {}
  local function walk(n)
    for _, c in ipairs(n.children) do
      if c.tag then els[#els + 1] = c walk(c) else texts[#texts + 1] = c end
    end
  end
  walk(root)
  return els, texts
end
local function detach(n)
  local p = n.parent
  for i, c in ipairs(p.children) do if c == n then table.remove(p.children, i) break end end
end
local function setClass(n, v)
  n.attrs.class = v
  if not v then n.cls = nil return end
  n.cls = {}
  for w in v:gmatch("%S+") do n.cls[w] = true end
end
local function inside(n, q) while n do if n == q then return true end n = n.parent end end
-- trees of their own: a slot, rules on the host, a sheet that changes
local INNER = {"p{color:#f00}:host(.a) b{color:#00f}::slotted(span){background:#cfc}", "p{background:#eee}:host{padding-left:16px}:host([data-x]) p{color:#0a0}"}
local function shade(n, css)
  local s = element("#fragment")
  local style = element("style")
  add(style, {text = css})
  add(s, style)
  for _ = 1, rnd(3) do local k = rnd(3) add(s, k == 1 and element("slot") or gen(2)) end
  add(s, element("p")) add(s.children[#s.children], {text = pick(WORDS)})
  s.host, s.mode, n.shadow = n, "open", s
end
local STYLES = {"color:#f0f", "background:#000;color:#fff", "width:40%", "padding:12px 8px", "display:none", "float:left", "margin-top:24px", "position:absolute;left:40px;top:12px", "text-align:right"}
local function mutate(p, body)
  local els, texts = all(body)
  if p.shades and rnd(3) == 1 then
    local hosts, free = {}, {}
    for _, n in ipairs(els) do
      if n.shadow then hosts[#hosts + 1] = n
      elseif n.tag == "div" or n.tag == "span" or n.tag == "p" then free[#free + 1] = n end
    end
    if #free > 0 and (#hosts == 0 or rnd(4) == 1) then shade(pick(free), pick(INNER)) p.root.scoped = true return true end
    if #hosts > 0 then
      local s = pick(hosts).shadow
      if rnd(4) == 1 then s.children[1].children[1].text = pick(INNER) return true end
      body = s
      els, texts = {}, {}
      for i = 2, #s.children do local c = s.children[i] if c.tag and c.tag ~= "slot" then els[#els + 1] = c for _, t in ipairs(c.children) do if t.text then texts[#texts + 1] = t end end end end
    end
  end
  local k = rnd(12)
  if k == 1 and #texts > 0 then pick(texts).text = pick(WORDS)
  elseif k == 2 then local n = #els > 0 and pick(els) or body if n.tag ~= "img" and n.tag ~= "input" then add(n, gen(2), rnd(#n.children + 1)) end
  elseif k == 3 and #els > 0 then detach(pick(els))
  elseif k == 4 and #els > 1 then
    local n, to = pick(els), pick(els)
    if not inside(to, n) and to.tag ~= "img" and to.tag ~= "input" then detach(n) add(to, n, rnd(#to.children + 1)) end
  elseif k == 5 and #els > 0 then setClass(pick(els), classes())
  elseif k == 6 and #els > 0 then pick(els).attrs.style = rnd(3) > 1 and pick(STYLES) or nil
  elseif k == 7 and #els > 0 then local n = pick(els) n.attrs["data-x"] = n.attrs["data-x"] ~= "1" and "1" or nil
  elseif k == 8 and #els > 0 then local n = pick(els) if n.tag == "input" then if rnd(2) == 1 then n.val = pick(WORDS) else n.on = rnd(2) == 1 end end
  elseif k == 9 then setClass(body, classes())
  else return false end
  return true
end
local function clone(n)
  if n.text then return {text = n.text} end
  local c = element(n.tag)
  for k, v in pairs(n.attrs) do c.attrs[k] = v end
  setClass(c, c.attrs.class)
  c.val, c.on, c.ust = n.val, n.on, n.ust
  for _, k in ipairs(n.children) do add(c, clone(k)) end
  if n.shadow then c.shadow = clone(n.shadow) c.shadow.host = c end
  c.scoped = n.scoped
  return c
end
local function screen(st, h)
  local out = {}
  -- over a photo the 16 colours may be those of the drawing before: compares the points they were chosen from
  local points = next(st.pho) and st.raw
  for i = 1, 16 do out[#out + 1] = points and "" or tostring(st.pal[i]) end
  for y = 1, h do
    local row = (st.text[y] or "") .. "|" .. (st.fg[y] or "") .. "|" .. (st.bg[y] or "")
    if points and points.ch[y] then
      local t = {}
      for x = 1, points.w do
        local q = points.sub[y][x]
        t[x] = points.ch[y][x] .. points.fg[y][x] .. "," .. points.bg[y][x] .. (q and table.concat(q, ",") or "")
      end
      row = table.concat(t, " ")
    end
    out[#out + 1] = row
    local l = {}
    for _, k in ipairs(st.links[y] or {}) do l[#l + 1] = k[1] .. "-" .. k[2] .. tostring(type(k[3]) == "string" and k[3] or "label") end
    out[#out + 1] = table.concat(l, ",")
  end
  local c = {}
  for _, k in ipairs(st.ctls or {}) do c[#c + 1] = ("%s %d %d %d %d %s"):format(k.n.tag, k.x1, k.y1, k.x2, k.y2, tostring(k.under)) end
  table.sort(c)
  out[#out + 1] = table.concat(c, ";")
  return out
end
local function show(t, h) for y = 1, h do io.write(t[16 + 2 * y - 1]:gsub("|.*", ""):gsub("[\128-\255]", "#"), "|\n") end end

-- one drawing per box and painting (a plain photo is dithered in place the first time): a photo, one with holes and soft edges, an icon
local drawings = {}
local function drawing(b, _, _, tw, th)
  local key = b
  if not drawings[key] then
    local px, al = {}, b.src ~= "a.png" and {} or nil
    for o = 1, tw * th do
      local x, y = (o - 1) % tw, math.floor((o - 1) / tw)
      px[o] = b.src == "c.svg" and 0x224466 or (x * 37 + y * 11) % 256 * 65536 + (x * 5 + y * 23) % 256 * 256 + (x + y) * 7 % 256
      if al then al[o] = math.floor(x / 5 + y / 7) % 3 / 2 end
    end
    drawings[key] = {w = tw, h = th, px = px, a = al, dith = b.src ~= "c.svg", exact = b.src == "c.svg"}
  end
  return drawings[key]
end
local ent = function(s) return s end
local fails, total, reused, rows = 0, 0, 0, 0
local names = {}
for k in pairs(SHEETS) do names[#names + 1] = k end
table.sort(names)
local only = os.getenv("CSS")
for case = FIRST, FIRST + CASES - 1 do
  seed = case * 7919 + 13
  for _ = 1, 3 do rnd(10) end
  local name = only or names[case % #names + 1]
  local p = E.parse{html = "<style>" .. BASE .. SHEETS[name] .. "</style><body></body>", entities = ent, load = function() return {} end}
  p.shades = name == "shadow"
  local body
  local function find(n) for _, c in ipairs(n.children) do if c.tag == "body" then return c elseif c.tag then local r = find(c) if r then return r end end end end
  body = find(p.root)
  -- all classes exist from the start in half of the cases: the sheet is not re-read
  if rnd(2) == 1 then add(body, element("div", {class = table.concat(CLASSES, " "), style = "display:none", ["data-x"] = "1"})) end
  for _ = 1, 3 + rnd(5) do add(body, gen(1)) end
  local cols, lines = pick{30, 51}, pick{8, 40}
  local o = {cols = cols, rows = lines}
  E.rescan(p)
  local pg = E.render(p, o)
  local function paint(pg)
    drawings = {}
    local a = math.max(1, math.min(pg.h, lines) - lines + 1)
    return E.strip(pg, 1, math.max(a, math.min(pg.h, lines * 2)), name == "image" and drawing or function() end)
  end
  local st = paint(pg)
  pg.strip = st
  for step = 1, 8 do
    local did = false
    if name == "state" and rnd(2) == 1 then
      local els = all(body)
      if #els > 0 then
        local n = pick(els)
        E.state(p, {pg}, rnd(4) == 1 and {} or {hover = n, focus = rnd(2) == 1 and n or nil, visible = true})
        did = true
      end
    end
    if not did then
      for _ = 1, rnd(3) == 1 and rnd(4) or 1 do mutate(p, body) end
      E.rescan(p)
      pg = E.render(p, o)
    end
    local got = screen(paint(pg), pg.h)
    pg.strip = paint(pg)
    local root2 = clone(p.root)
    local p2 = {root = root2, sheets = p.sheets, classes = p.classes, ids = p.ids, tags = p.tags, title = p.title, hot = {}}
    for k, v in pairs(p.hot or {}) do p2.hot[k] = v end
    local full = E.render(p2, o)
    local want = screen(paint(full), full.h)
    total = total + 1
    local bad = pg.h ~= full.h and "altura " .. pg.h .. " ~= " .. full.h
    for i = 1, math.max(#want, #got) do if got[i] ~= want[i] and not bad then bad = "linha " .. i .. ":\n " .. tostring(got[i]):gsub("[\128-\255]", "#") .. "\n " .. tostring(want[i]):gsub("[\128-\255]", "#") end end
    if bad then
      fails = fails + 1
      print(("FAILED seed %d step %d sheet %s %dx%d: %s"):format(case, step, name, cols, lines, bad))
      if os.getenv("SHOW") then show(got, pg.h) print("-- certo") show(want, full.h) print(E.D.serialize and "" or "") end
      break
    end
  end
  if fails >= 8 then break end
end
assert(fails == 0, fails .. " casos diferentes")

-- reuse: changing a text in a big list redoes only the path to it and only its lines
do
  local html = {"<style>li{display:flex;justify-content:space-between}</style><body><p id=n>0</p><ul>"}
  for i = 1, 200 do html[#html + 1] = "<li><span>linha " .. i .. "</span><b>ok</b></li>" end
  local p = E.parse{html = table.concat(html) .. "</ul></body>", entities = ent, load = function() return {} end}
  local o = {cols = 40, rows = 17}
  E.rescan(p)
  local pg = E.render(p, o)
  pg.strip = E.strip(pg, 1, 25, function() end)
  local function boxes(f, out) out[f.b] = true for _, k in ipairs(f.kids) do boxes(k.f, out) end return out end
  local before = boxes(pg.fr, {})
  local function find(n, id) for _, c in ipairs(n.children) do if c.tag then if c.attrs.id == id then return c end local r = find(c, id) if r then return r end end end end
  -- the first repaint is full and starts recording what to reuse
  E.rescan(p)
  pg = E.render(p, o)
  pg.strip = E.strip(pg, 1, 25, function() end)
  before = boxes(pg.fr, {})
  find(p.root, "n").children[1].text = "1"
  E.rescan(p)
  local pg2 = E.render(p, o)
  local new = 0
  for b in pairs(boxes(pg2.fr, {})) do if not before[b] then new = new + 1 end end
  assert(new < 10, "caixas refeitas: " .. new)
  local st = E.strip(pg2, 1, 25, function() end)
  assert(st.repainted and st.repainted <= 6, "linhas repintadas: " .. tostring(st.repainted))
  local seen for y = 1, 3 do seen = seen or st.text[y]:match("^%s*1%s*$") end
  assert(seen, st.text[1] .. st.text[2])
end
-- the part of a linked photo that its box cuts off is not clickable
do
  local p = E.parse{html = "<body style=margin:0><a href=/x><div style='height:24px;overflow:hidden'><img src=a.png style='width:80px;height:96px'></div></a></body>", entities = ent, load = function() return {} end}
  E.rescan(p)
  local st = E.strip(E.render(p, {cols = 30, rows = 12}), 1, 8, drawing)
  assert(#st.links[1] > 0 and #st.links[4] == 0, "link outside the clip")
end
-- a box that changes over a big photo repaints its own rows only
do
  local p = E.parse{html = "<body style=margin:0><img src=a.png style='width:240px;height:288px'><div id=n style='position:absolute;left:16px;top:96px;width:48px;height:24px;background:#c00'></div></body>", entities = ent, load = function() return {} end}
  local o, pg, st = {cols = 30, rows = 24}, nil, nil
  local function draw() E.rescan(p) pg = E.render(p, o) st = E.strip(pg, 1, 24, drawing) pg.strip = st end
  draw() draw()
  local function find(n) for _, c in ipairs(n.children) do if c.tag then if c.attrs.id == "n" then return c end local r = find(c) if r then return r end end end end
  local n = find(p.root)
  n.attrs.style = n.attrs.style:gsub("#c00", "#00c")
  draw()
  assert(st.repainted and st.repainted > 0 and st.repainted <= 10, "rows of the photo repainted: " .. tostring(st.repainted))
  local ready, was = 0, st
  for y = 1, 24 do local _ = st.text[y] end
  n.attrs.style = n.attrs.style .. ";height:36px"
  draw()
  for y = 1, 24 do if rawget(st.text, y) then ready = ready + 1 assert(st.text[y] == was.text[y]) end end
  n.attrs.style = n.attrs.style:gsub("#00c", "#0c0")
  draw()
  local green = false
  for _, c in ipairs(st.pal) do if c == 0x00CC00 then green = true end end
  assert(green, "a new flat colour over a photo takes one of the 16")
  assert(ready >= 10, "rows of letters kept from the last drawing: " .. ready)
end
-- one scaled box or one shadow tree does not make every change rebuild the whole page
for _, extra in ipairs{"<div style='width:40px;height:24px;background:#c00;transform:scale(.5)'></div>",
  "<div><template shadowrootmode=open><style>p{color:#f00}</style><p>sombra</p></template></div>"} do
  local html = {"<body>" .. extra .. "<p id=n>0</p><ul>"}
  for i = 1, 200 do html[#html + 1] = "<li><span>linha " .. i .. "</span></li>" end
  local p = E.parse{html = table.concat(html) .. "</ul></body>", entities = ent, load = function() return {} end}
  local o, pg, st = {cols = 40, rows = 17}, nil, nil
  local function draw() E.rescan(p) pg = E.render(p, o) st = E.strip(pg, 1, 25, function() end) pg.strip = st end
  draw() draw()
  local function boxes(f, out) out[f.b] = true for _, k in ipairs(f.kids) do boxes(k.f, out) end return out end
  local before, new = boxes(pg.fr, {}), 0
  local function find(n, id) for _, c in ipairs(n.children) do if c.tag then if c.attrs.id == id then return c end local r = find(c, id) if r then return r end end end end
  find(p.root, "n").children[1].text = "1"
  draw()
  for b in pairs(boxes(pg.fr, {})) do if not before[b] then new = new + 1 end end
  assert(new < 10, "boxes rebuilt: " .. new)
  assert(st.repainted and st.repainted <= 8, "rows repainted: " .. tostring(st.repainted))
end
-- shadow tree: the repaint keeps going with its own sheets
do
  local p = E.parse{html = "<body><div><template shadowrootmode=open><style>p{color:#f00}</style><p>sombra</p></template></div><p>fora</p></body>", entities = ent, load = function() return {} end}
  local o = {cols = 30, rows = 8}
  local function draw() E.rescan(p) local pg = E.render(p, o) return screen(E.strip(pg, 1, pg.h, function() end), pg.h) end
  local first = table.concat(draw(), "\n")
  for k = 1, 3 do assert(table.concat(draw(), "\n") == first, "sombra no redesenho " .. k) end
end
-- a word cut at a narrow width comes back whole when the same box gets room
do
  local p = E.parse{html = "<body style=margin:0><div style=display:flex><div style='flex:1;min-width:0;overflow:hidden'>abcdefghijklmnop</div><div style=flex-shrink:0>xxxxxxxxxxxxx</div></div></body>", entities = ent, load = function() return {} end}
  local o = {cols = 20, rows = 8}
  local function draw() E.rescan(p) local pg = E.render(p, o) return table.concat(screen(E.strip(pg, 1, pg.h, function() end), pg.h), "\n") end
  draw() draw()
  local function last(n) for i = #n.children, 1, -1 do local c = n.children[i] if c.tag then return last(c) end end return n end
  last(p.root).children[1].text = "y"
  assert(draw():find("abcdefghijklmnop", 1, true), "a palavra perdeu o comeco")
end
print("INCREMENTAL OK", total .. " screens")
