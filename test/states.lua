-- states (:hover, :focus, :checked...): the real browser, tapping the screen
dofile("test/sim.lua")
local PAGE = [[<title>Estados</title><style>body{margin:0;background:#fff}form{margin:0}p{margin:0}
.b{background:#000;color:#fff;border:0}.b:hover{background:#f00}
.m ul{display:none;margin:0}.m:hover ul{display:block}
#q:focus ~ button{background:#00f;color:#fff}
.w:focus-within p{color:#0f0}
#c:checked + label{color:#f0f}
#c:not(:checked) ~ .z{display:none}
input:placeholder-shown ~ .ph{color:#f80}</style>
<p><button type=button class=b>Cor</button></p>
<div class=m><a href=/menu>Menu</a><ul><li><a href=/sub>Sub</a></li></ul></div>
<form action=/get><div class=w><input id=q name=q placeholder=busca><button>Vai</button><p>dentro</p><span class=ph>vazio</span></div></form>
<p><input type=checkbox id=c><label for=c>Marca</label><span class=z> visivel</span></p>
<p><a href=/fim>fim</a></p>]]
local PLAIN = [[<title>Plano</title><p>nada <a href=/x>x</a></p>]]
local log = {}
http.get = function(o)
  local path = o.url:match("^https://t%.test(.*)$")
  if not path then return nil, "outside" end
  log[#log + 1] = path
  local body = path == "/s" and PAGE or path == "/p" and PLAIN or "<title>Eco</title><p>eco"
  return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return body end,
    getResponseCode = function() return 200 end, close = function() end}
end
MON = nil MONS = {}
PC.w, PC.h = 40, 20
local fails, E, builds = 0, nil, 0
local function eq(a, b, m) if a ~= b then fails = fails + 1 print("FAILED " .. m .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end end
local function find(s)
  for y = 2, PC.h - 1 do local r = PC.rows[y] local x = r and r[1]:find(s, 1, true) if x then return x, y end end
end
local function color(s, plane)
  local x, y = find(s)
  if not x then return "gone" end
  local c = PC.rows[y][plane]:sub(x, x)
  return ("%06x"):format(PC.pal[tonumber(c, 16) + 1] or 0)
end
local function fg(s) return color(s, 2) end
local function bg(s) return color(s, 3) end
local function near(c, r, g, b)
  local v = tonumber(c, 16)
  return v ~= nil and math.abs(math.floor(v / 65536) - r) < 90 and math.abs(math.floor(v / 256) % 256 - g) < 90 and math.abs(v % 256 - b) < 90
end
local function at(s) local x, y = find(s) assert(x, "not found " .. s) return x, y end
local steps = coroutine.wrap(function()
  local function tap(s) local x, y = at(s) coroutine.yield({"mouse_click", 1, x, y}) coroutine.yield({"mouse_up", 1, x, y}) end
  local function key(k) coroutine.yield({"key", k}) end
  eq(near(bg("Cor"), 0, 0, 0), true, "button before " .. bg("Cor"))
  tap("Cor") eq(near(bg("Cor"), 255, 0, 0), true, "button :hover " .. bg("Cor"))
  eq(find("Sub"), nil, "menu closed")
  tap("Menu") eq(find("Sub") ~= nil, true, "menu opens on first tap") eq(log[#log], "/s", "no follow")
  eq(near(bg("Cor"), 0, 0, 0), true, "button drops the hover " .. bg("Cor"))
  tap("fim") eq(log[#log], "/fim", "plain link follows on first tap")
  key(keys.backspace)
  eq(near(fg("vazio"), 255, 136, 0), true, "placeholder-shown " .. fg("vazio"))
  tap("busca")
  eq(near(bg("Vai"), 0, 0, 255), true, "input:focus ~ button " .. bg("Vai"))
  eq(near(fg("dentro"), 0, 255, 0), true, "focus-within " .. fg("dentro"))
  coroutine.yield({"char", "a"})
  eq(near(fg("vazio"), 255, 136, 0), false, "placeholder releases " .. fg("vazio"))
  eq(find("visivel"), nil, "not checked hides")
  tap("Marca")
  eq(near(fg("Marca"), 255, 0, 255), true, "checked + label " .. fg("Marca"))
  eq(find("visivel") ~= nil, true, "checked shows")
  eq(near(bg("Vai"), 0, 0, 255), false, "focus left the field " .. bg("Vai"))
  tap("Menu") tap("Menu") eq(log[#log], "/menu", "second tap follows")
  key(keys.backspace)
  -- dragging with the button pressed carries the :hover
  local x, y = at("Cor")
  coroutine.yield({"mouse_click", 1, 1, PC.h - 2}) coroutine.yield({"mouse_drag", 1, x, y})
  eq(near(bg("Cor"), 255, 0, 0), true, "drag carries the hover " .. bg("Cor"))
  coroutine.yield({"mouse_up", 1, x, y})
  coroutine.yield(nil)
end)
function IDLE() return steps() end
assert(pcall(assert(loadfile("/nexus/web.lua")), "https://t.test/s"))
print(fails == 0 and "STATES OK" or fails .. " failures")
-- page with no state rule: nothing is cached and the tap does not recompute
do
  local E = assert(loadfile("src/nexus/engine/init.lua"))("src/nexus/engine")
  local p = E.parse({html = PLAIN, entities = function(s) return s end, load = function() return {} end})
  local pg = E.render(p, {cols = 40, rows = 18})
  eq(pg.bk, nil, "without states does not keep the cascade")
  local dirty = E.state(p, {pg}, {hover = p.root.children[1]})
  eq(#dirty, 0, "without states does not repaint")
  -- color only: repaints without rebuilding; display: rebuilds
  p = E.parse({html = "<style>a:hover{color:#f00}b:hover{display:block}</style><p><a href=/x>x</a> <b>y</b></p>", entities = function(s) return s end, load = function() return {} end})
  pg = E.render(p, {cols = 40, rows = 18})
  local function get(n, tag) for _, c in ipairs(n.children) do if c.tag == tag then return c end local r = c.tag and get(c, tag) if r then return r end end end
  local function box(f, tag) if f.b.n and f.b.n.tag == tag then return f.b end for _, k in ipairs(f.kids) do local r = box(k.f, tag) if r then return r end end for _, r in ipairs(f.runs) do if r.b.n and r.b.n.tag == tag then return r.b end end end
  local function words(f, out) for _, r in ipairs(f.runs) do out[r.t] = r.b end for _, k in ipairs(f.kids) do words(k.f, out) end return out end
  E.state(p, {pg}, {hover = get(p.root, "a")}) E.state(p, {pg}, {}) -- the first change stores what can be reused
  local before = words(pg.fr, {})
  eq(#E.state(p, {pg}, {hover = get(p.root, "a")}), 1, "color changes")
  eq(words(pg.fr, {}).y, before.y, "color: the neighbour is not redone")
  eq(words(pg.fr, {}).x, before.x, "color: without rebuilding the link")
  local h = pg.h
  E.state(p, {pg}, {hover = get(p.root, "b")})
  eq(pg.h > h, true, "display: rebuilds")
  p = E.parse({html = "<style>p:target{display:none}</style><p id=a>x</p>", entities = function(s) return s end, load = function() return {} end})
  p.fragment = "a"
  E.render(p, {cols = 40, rows = 18})
  eq(p.target.ust.target, true, ":target by #id")
  print(fails == 0 and "STATES OK (engine)" or fails .. " failures in the engine")
end
-- rebuilding the page (a script changed it) does not read the CSS again; only when something it depends on changes
do
  local E = assert(loadfile("src/nexus/engine/init.lua"))("src/nexus/engine")
  local reads, add = 0, E.C.add
  E.C.add = function(...) reads = reads + 1 return add(...) end
  local p = E.parse({html = "<style>p{color:#f00}.n{display:none}</style><p id=a>um</p><p>dois</p>", entities = function(s) return s end, load = function() return {} end})
  local function render(cols) reads = 0 E.rescan(p) return E.render(p, {cols = cols or 40, rows = 18}) end
  local function get(n, id) for _, c in ipairs(n.children) do if c.attrs and c.attrs.id == id then return c end local r = c.tag and get(c, id) if r then return r end end end
  local first = render()
  eq(reads > 0, true, "first build reads the CSS")
  local again = render()
  eq(reads, 0, "nothing changed: CSS cached")
  eq(again.h, first.h, "same page")
  eq(again.rules, first.rules, "mesmas regras")
  local a = get(p.root, "a")
  a.cls, a.attrs.class = {n = true}, "n" -- class the page did not use yet
  local hidden = render()
  eq(reads > 0, true, "new class: reads again")
  eq(hidden.h < first.h, true, "the new class rule applies")
  a.cls, a.attrs.class = {}, nil
  eq(render().h, first.h, "class removed")
  eq(reads, 0, "one class fewer does not ask for a read")
  p.sheets[1].css = "p{display:none}"
  eq(render().h < first.h, true, "swapped sheet applies")
  render(30)
  eq(reads > 0, true, "another width reads again (@media)")
  print(fails == 0 and "STATES OK (cached)" or fails .. " failures in the cached CSS")
end
-- keys pressed while the page is rebuilt by :focus are not lost
do
  local page = "<title>T</title><style>input:focus{padding:6px}</style><form action=/get><input id=q name=q placeholder=busca></form>" .. ("<p>linha <b>de</b> texto</p>"):rep(400)
  http.get = function() return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return page end,
    getResponseCode = function() return 200 end, close = function() end} end
  local n = 0
  local steps = coroutine.wrap(function()
    local x, y = at("busca")
    Q[#Q + 1] = {"mouse_click", 1, x, y}
    for c in ("oi"):gmatch(".") do Q[#Q + 1] = {"char", c} end
    coroutine.yield({"mouse_up", 1, x, y})
    coroutine.yield({"nada"})
    eq(find("oi") ~= nil, true, "typed during the rebuild")
    n = 1
    coroutine.yield(nil)
  end)
  local t = os.clock()
  function IDLE() if os.clock() - t < 0.5 then return {"nada"} end return steps() end
  PC.rows = {}
  assert(pcall(assert(loadfile("/nexus/web.lua")), "https://t.test/s"))
  eq(n, 1, "reached the end")
  print(fails == 0 and "KEYS OK" or fails .. " failures")
end
