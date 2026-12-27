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
print("STACKING OK")
