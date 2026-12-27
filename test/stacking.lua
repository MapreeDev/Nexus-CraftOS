-- stacking contexts: a positioned box with z-index auto lets z-index children out,
-- and a fixed box stays inside the stacking context of its ancestors
dofile("test/env.lua")
if jit then jit.off() end
colors = {}
local E = assert(loadfile("src/nexus/engine/init.lua"))("src/nexus/engine")
local function screen(body)
  local p = E.parse{html = "<style>body{margin:0}div,p,nav,header{margin:0}.f{position:fixed;left:0;right:0;top:0;height:36px}</style><body>" .. body,
    entities = function(s) return s end, load = function() return {} end}
  local pg = E.render(p, {cols = 20, rows = 5})
  local st = E.strip(pg, 1, math.min(pg.h, 5))
  return st.text[1] or ""
end
local function top(body, want)
  local s = screen(body)
  assert(s:find(want, 1, true), "falhou: expected " .. want .. " on top, got [" .. s .. "] of " .. body)
end
local function box(z, text, more)
  return "<div style='position:absolute;top:0;left:0;width:160px;height:12px;background:#fff;" .. (z and "z-index:" .. z or "") .. (more or "") .. "'>" .. text .. "</div>"
end
top("<div style='position:relative'>" .. box(20, "OVER") .. "</div>" .. box(10, "CARD"), "OVER")
top("<div style='position:relative'><div style='position:relative'>" .. box(20, "OVER") .. "</div></div>" .. box(10, "CARD"), "OVER")
top("<div style='position:relative;z-index:1'>" .. box(999, "IN") .. "</div>" .. box(2, "OUT"), "OUT")
top("<div style='position:relative;opacity:.9'>" .. box(999, "IN") .. "</div>" .. box(2, "OUT"), "OUT")
-- the header's nav has a higher number than the dialog, but lives in a lower context
top("<header style='position:relative;z-index:50'><nav class=f style='z-index:100;background:#000;color:#fff'>HEADER</nav></header>"
  .. "<div style='position:relative;z-index:100'><div class=f style='background:#fff'>DIALOG</div></div>", "DIALOG")
top("<div style='position:relative;z-index:100'><div class=f style='background:#fff'>DIALOG</div></div>"
  .. "<nav class=f style='z-index:60;background:#000;color:#fff'>HEADER</nav>", "DIALOG")
top("<div class=f style='z-index:5;background:#fff'>FIXED</div><p style='position:relative;z-index:1'>low</p>", "FIXED")
-- a rebuild for a new state keeps the fixed boxes where this screen's page was drawn
local p = E.parse{html = "<style>body{margin:0}.f{position:fixed;top:0}a{display:block}a:hover{height:24px}</style><a id=a>x</a><div class=f>FIXED</div>",
  entities = function(s) return s end, load = function() return {} end}
local function fixedY(pg) for _, k in ipairs(pg.fr.kids) do if k.f.b.s.pos == "fixed" then return k.y end end end
local one = E.render(p, {cols = 20, rows = 5, top = 48})
E.render(p, {cols = 30, rows = 5, top = 96})
local a
local function find(n) for _, c in ipairs(n.children) do if c.attrs and c.attrs.id == "a" then a = c elseif c.tag then find(c) end end end
find(p.root)
local dirty = E.state(p, {one}, {hover = a})
assert(dirty[1] and fixedY(one) == 48, "falhou: fixed box moved to " .. tostring(fixedY(one)))
-- screens of other sizes scroll their own fragment: none changes what the element was asked to show
p = E.parse{html = "<style>body{margin:0}p{margin:0}</style><div id=s style='height:24px;overflow:auto'>" .. ("<p>x</p>"):rep(20) .. "</div><div style='height:12px;overflow:auto' id=t></div>",
  entities = function(s) return s end, load = function() return {} end}
local function scroller(pg) local function walk(f) for _, k in ipairs(f.kids) do if k.f.sh then return k.f end local r = walk(k.f) if r then return r end end end return walk(pg.fr) end
local f = scroller(E.render(p, {cols = 20, rows = 10}))
f.b.n.scrolly = 100
E.scroll(f, 30)
assert(f.sy == 30 and f.b.n.scrolly == 100, "falhou: a fragment rewrote the offset: " .. f.b.n.scrolly)
-- what an opaque box covers leaves nothing behind for its text: not a rounded corner, not an icon
local function under(below, getimg)
  local p = E.parse{html = "<style>body{margin:0;background:#000}</style><body>" .. below
    .. "<div style='position:absolute;top:0;left:0;width:160px;height:60px;background:#fff'>abcdefghijklmnopqrst</div>",
    entities = function(s) return s end, load = function() return {} end}
  local pg = E.render(p, {cols = 20, rows = 5})
  local st = E.strip(pg, 1, 5, getimg)
  local bg = st.bg[1]
  assert(bg == bg:sub(1, 1):rep(#bg), "falhou: stale background under " .. below .. ": " .. bg)
end
under("<div style='width:64px;height:48px;border-radius:16px;background:#f00'></div>")
under("<img src=i style='display:block;width:16px;height:12px'>", function(_, _, _, tw, th)
  local px = {} for i = 1, tw * th do px[i] = i % 2 == 0 and 0xFF0000 or 0x00FF00 end
  return {w = tw, h = th, px = px, exact = true}
end)
print("STACKING OK")
