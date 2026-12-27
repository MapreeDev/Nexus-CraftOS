-- large letters are wider than the site's font: a nowrap title that does not fit its box in them
-- takes smaller letters, and wraps when not even those fit
dofile("test/env.lua")
if jit then jit.off() end
colors = {}
local E = assert(loadfile("src/nexus/engine/init.lua"))("src/nexus/engine")
local function lay(body)
  local p = E.parse{html = "<style>body{margin:0}h3{margin:0;font-size:24px;white-space:nowrap}.row{display:flex}"
    .. ".col{display:flex;flex-direction:column;align-items:center;width:240px}</style><body>" .. body,
    entities = function(s) return s end, load = function() return {} end}
  local runs = {}
  local function walk(f, x, y)
    for _, r in ipairs(f.runs) do runs[#runs + 1] = {x = x + r.x, y = y + r.y, t = r.t, big = r.big, w = 8 * (r.big and E.V.bigWidth((r.t:gsub(" ", "")), r.big) + select(2, r.t:gsub(" ", "")) or #r.t)} end
    for _, k in ipairs(f.kids) do walk(k.f, x + k.x, y + k.y) end
  end
  walk(E.render(p, {cols = 60, rows = 10}).fr, 0, 0)
  return runs
end
local function col(t) return "<div class=col><h3>" .. t .. "</h3></div>" end
local r = lay("<div class=row>" .. col("alpha and bravo charlie") .. col("delta echo foxtrot golf") .. "</div>")
assert(#r == 2 and not r[1].big and not r[2].big, "falhou: expected small letters")
assert(r[1].x >= 0 and r[1].x + r[1].w <= 240 and r[2].x >= 240 and r[2].x + r[2].w <= 480, "falhou: titles overlap: " .. r[1].x .. "+" .. r[1].w .. " " .. r[2].x)
r = lay(col("alpha"))
assert(r[1].big == 2, "falhou: a title that fits keeps large letters")
r = lay(col("alpha and bravo charlie delta echo foxtrot golf hotel"))
assert(#r == 2 and r[2].y > r[1].y, "falhou: expected the title to wrap")
for _, q in ipairs(r) do assert(q.x >= 0 and q.x + q.w <= 240, "falhou: out of the box: " .. q.x .. "+" .. q.w) end
-- lines of large letters are the same whole number of rows apart, whatever the site's line height
for _, lh in ipairs{1.1, 1.2, 1.45} do
  r = lay("<div style='font-size:48px;line-height:" .. lh .. ";width:400px'><span style='display:block'>one</span><span style='display:block'>two</span>six<br>ten<br>end</div>")
  local rows = {}
  for i, q in ipairs(r) do rows[i] = math.floor(q.y / 12 + 0.5) end
  table.sort(rows)
  for i = 3, #rows do assert(rows[i] - rows[i - 1] == rows[2] - rows[1], "falhou: uneven rows " .. table.concat(rows, " ") .. " at " .. lh) end
end
print("BIGFIT OK")
