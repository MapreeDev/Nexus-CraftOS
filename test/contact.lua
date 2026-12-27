-- contact form (site.test /pricing): decoration over the text, field border and lines made with gap
dofile("test/env.lua")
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
-- 1. decorative stroke behind the heading: keeps its color and does not erase text
local s = run("body{background:#1a382e;color:#fff}img{position:absolute;top:12px;left:0;width:240px;height:36px}p{margin:0}",
  "<div style='position:relative'><img src=a.svg alt=''><p>um</p><p>dois</p><p>tres</p></div>", 40, 6, 0x1E4739)
assert(s.text[2]:find("dois") and s.text[3]:find("tres"), "failed: the decoration erased the text")
local i = tonumber(s.bg[2]:sub(20, 20), 16)
local c = s.pal[i + 1] or s.pal[i]
local r = type(c) == "number" and math.floor(c / 65536) or c[1]
assert(r < 0x60, "failed: the decoration was lightened")
-- 2. 1px lines between grid cells, made with the parent background
s = run("dl{display:grid;grid-template-columns:1fr 1fr;gap:1px;border:1px solid #aaa;background:#aaa;margin:12px 16px}dl div{background:#fff;padding:12px}",
  "<dl><div>um</div><div>dois</div><div>tres</div><div>quatro</div></dl>", 40, 9)
local rows = 0
for y = 1, 9 do if s.text[y]:sub(6, 14):find("^[\128-\159]+$") then rows = rows + 1 end end
assert(rows >= 2, "failed: grid lines missing: " .. rows)
local _, bars = s.text[3]:gsub("[\128-\159]", "")
assert(bars >= 3, "failed: grid columns missing: " .. bars)
-- round menu button over a dotted photo: the three strokes and the corners show (site.test home)
do
  local p = E.parse{html = [[<style>body{margin:0}.c{position:relative;width:160px;height:96px}img{position:absolute;inset:0;width:160px;height:96px}
    .m{position:absolute;top:24px;left:48px;width:40px;height:39px;border-radius:99px;background:rgba(255,255,255,.15)}
    .m span{position:absolute;left:11.5px;width:16px;height:1.5px;background:#fff}</style>
    <div class=c><img src=a.jpg><div class=m><span style="top:13.25px"></span><span style="top:18.75px"></span><span style="top:24.25px"></span></div></div>]],
    entities = function(s) return s end, load = function() return {} end}
  local pg = E.render(p, {cols = 20, rows = 8})
  local s = E.strip(pg, 1, 8, function(_, _, _, tw, th)
    local px = {}
    for i = 1, tw * th do px[i] = i % 2 == 0 and 0x283C70 or 0x304880 end
    return {w = tw, h = th, px = px, nw = tw, nh = th}
  end)
  local white, corner = 0, {}
  for y = 1, 8 do for x = 1, 20 do
    local c, f, b = s.text[y]:byte(x), tonumber(s.fg[y]:sub(x, x), 16), tonumber(s.bg[y]:sub(x, x), 16)
    if c >= 128 and c < 160 then
      for _, k in ipairs{f, b} do local v = s.pal[k + 1] if v and v >= 0xD0D0D0 then white = white + 1 end end
    end
  end end
  assert(white >= 4, "failed: menu icon vanished over the photo: " .. white)
  assert(s.text[3]:byte(7) >= 128, "failed: round button became square over the photo")
end
-- scale shrinks a frame of images only (the site.test plane), with the script value or the one computed by CSS
for _, k in ipairs{"0.5", "var(--fit, tan(atan2(100cqw, 320px)))", "50%"} do
  local got
  local p = E.parse{html = "<style>body{margin:0}.c{position:relative;width:160px;height:96px}.q{position:absolute;top:0;left:0;width:320px;height:192px;transform-origin:0 0;scale:" .. k
    .. "}.q img{position:absolute;left:80px;top:48px;width:160px;height:96px}</style><div class=c><div class=q><img src=a.png></div></div>", entities = function(s) return s end, load = function() return {} end}
  E.strip(E.render(p, {cols = 40, rows = 12}), 1, 12, function(_, w, h) got = w .. "x" .. h end)
  assert(got == "80x48", "failed: scale " .. k .. ": " .. tostring(got))
end
-- a hard space in a heading does not drop the large letter
s = run("h1{font-size:40px;margin:0}", "<h1>ab\160cd</h1>", 40, 5)
for y = s.a, s.b do assert(not s.text[y]:find("ab", 1, true), "failed: heading with hard space came out in small letters") end
-- 3. tall field: the border closes at top and bottom, in the real browser
dofile("test/sim.lua")
local page = "<title>f</title><style>body{margin:0;background:#fff}input{height:60px;width:240px;border:1px solid #888;padding:12px 16px;box-sizing:border-box}</style><input placeholder=nome>"
http.get = function() return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return page end, getResponseCode = function() return 200 end, close = function() end} end
MON = nil MONS.right = nil PC.w, PC.h = 50, 12
function IDLE()
  local at
  for y = 1, 12 do if PC.rows[y] and PC.rows[y][1]:find("nome", 1, true) then at = y end end
  assert(at, "failed: no field")
  assert(PC.rows[2][1]:find("\131\131\131\131"), "failed: field without top border")
  assert(PC.rows[6][1]:find("\143\143\143\143"), "failed: field without bottom border")
  print("CONTACT OK")
end
assert(loadfile("/nexus/web.lua"))("https://t.test/")
