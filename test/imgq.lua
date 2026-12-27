-- image fidelity: aspect ratio, position in points, and flat art without dithering
dofile("test/env.lua")
colors = {}
local E = assert(loadfile("src/nexus/engine/init.lua"))("src/nexus/engine")
-- draws the page and returns the box (in points) of everything that is not white
local function ink(body, im)
  local p = E.parse{html = "<style>body{margin:0;background:#fff}div,svg,img{display:block}</style>" .. body, entities = function(s) return (s:gsub("&quot;", "\"")) end, load = function() return {} end}
  local pg = E.render(p, {cols = 40, rows = 20})
  local s = E.strip(pg, 1, 20, function(b, W, H, tw, th)
    if b.svg then return E.decode(b.svg, W, H, tw, th, b.s.color) end
    local r = E.resample(im, tw, th, b.s.fit)
    r.nw, r.nh = im.nw, im.nh
    return r
  end)
  local x0, y0, x1, y1 = 1e9, 1e9, -1, -1
  for y = 1, 20 do
    for x = 1, 40 do
      local c = s.text[y] and s.text[y]:byte(x) or 32
      local f, b = tonumber((s.fg[y] or ""):sub(x, x), 16), tonumber((s.bg[y] or ""):sub(x, x), 16)
      for k = 0, 5 do
        local on = c >= 128 and c < 160 and k < 5 and math.floor((c - 128) / 2 ^ k) % 2 == 1
        local i = on and f or b
        if i and s.pal[i + 1] ~= 0xFFFFFF then
          local dx, dy = (x - 1) * 2 + k % 2, (y - 1) * 3 + math.floor(k / 2)
          x0, y0, x1, y1 = math.min(x0, dx), math.min(y0, dy), math.max(x1, dx), math.max(y1, dy)
        end
      end
    end
  end
  return x0, y0, x1 - x0 + 1, y1 - y0 + 1
end
local function square(n) return ('<svg width="%d" height="%d" viewBox="0 0 1 1"><rect width="1" height="1" fill="#000"/></svg>'):format(n, n) end
for _, n in ipairs{16, 32, 64} do
  local _, _, w, h = ink(square(n))
  assert(w == h and w >= math.floor(n / 4) - 1, ("square of %dpx came out %dx%d"):format(n, w, h))
end
-- natural-size background in the middle of the box: position per point, not per letter
local function flat(n, v) local px = {} for i = 1, n * n do px[i] = v end return {w = n, h = n, px = px, nw = n, nh = n} end
local x, y, w, h = ink("<div style='width:49px;height:40px;background:no-repeat center url(a.png)'></div>", flat(21, 0))
assert(x == 4 and y == 2 and w == 5 and h == 5, ("magnifier at %d,%d %dx%d"):format(x, y, w, h))
-- a box that does not fall on the letter grid does not flatten the drawing
_, _, w, h = ink([[<div style="margin-top:7px;width:200px;height:200px;background:no-repeat center/100% url(&quot;data:image/svg+xml,%3Csvg viewBox='0 0 1 1'%3E%3Crect width='1' height='1'/%3E%3C/svg%3E&quot;)"></div>]])
assert(w == h and w >= 47, ("svg background came out %dx%d"):format(w, h))
-- flat art gets no dithering; a photo does
local logo, photo = {w = 64, h = 64, px = {}}, {w = 64, h = 64, px = {}}
for i = 1, 4096 do
  logo.px[i] = (i % 64 < 32) and 0xDE5833 or 0xFFFFFF
  photo.px[i] = (i * 3 % 256) * 65536 + (math.floor(i / 16) % 256) * 256 + (i * 7 % 256)
end
local l = E.resample(logo, 32, 32)
assert(not l.dith and l.px[1] == 0xDE5833, "logo with dithering")
assert(E.resample(photo, 32, 32).dith, "photo without dithering")
-- the posterized photo does not darken: the average of the dots stays the image's
local P = assert(loadfile("src/nexus/engine/paint.lua"))()({})
local soma, n = 0, 0
local noise = {w = 40, h = 30, px = {}, dith = true}
for i = 1, 1200 do local v = 60 + i * 37 % 128 noise.px[i] = v * 65793 soma = soma + v end
local p = E.parse{html = "<style>body{margin:0}img{display:block;width:160px;height:120px}</style><img src=a.png>", entities = function(s) return s end, load = function() return {} end}
local pg = E.render(p, {cols = 40, rows = 20})
local cv = P.paint(pg.fr, 40, 1, 10, function() return noise end)
local got = 0
for y = 1, 10 do for x = 1, 20 do for i = 1, 6 do got = got + cv.sub[y][x][i] % 256 n = n + 1 end end end
assert(math.abs(got / n - soma / 1200) < 1, ("photo darkened %.1f"):format(soma / 1200 - got / n))
-- image over a border line does not erase the line
local q = E.parse{html = "<style>body{margin:0}hr{margin:0;border:0;border-top:1px solid #000;width:160px}img{display:block;margin-top:-1px;width:32px;height:24px}</style><hr><img src=a.png>", entities = function(s) return s end, load = function() return {} end}
local qg = E.render(q, {cols = 40, rows = 20})
local qc = P.paint(qg.fr, 40, 1, 3, function(b, W, H, tw, th)
  local px, a = {}, {} for i = 1, tw * th do px[i], a[i] = 0xFF0000, i <= tw and 0 or 1 end
  return {w = tw, h = th, px = px, a = a, exact = true}
end)
local riscos = 0
for y = 1, 3 do local c = qc.sub[y][1] if c and c[1] == 0 and c[2] == 0 then riscos = riscos + 1 end end
assert(riscos == 1, "the image erased the border")
-- one-color icon: solid stroke in its color, no gray in the middle
local function canvas(html, im)
  local d = E.parse{html = "<style>body{margin:0;background:#000}div{width:32px;height:24px;background:url(a.png) no-repeat}</style>" .. html, entities = function(s) return s end, load = function() return {} end}
  return P.paint(E.render(d, {cols = 40, rows = 20}).fr, 40, 1, 4, function(b, W, H, tw, th)
    local px, a = {}, {} for i = 1, tw * th do px[i], a[i] = 0xFFFFFF, im(i, tw) end
    return {w = tw, h = th, px = px, a = a, exact = true}
  end)
end
local thin = canvas("<div></div>", function(i, w) local x = (i - 1) % w return x == 1 and 0.6 or x == 2 and 0.25 or 0 end)
local cheios = 0
for y = 1, 2 do for _, q in pairs(thin.sub[y]) do for i = 1, 6 do
  assert(q[i] == 0 or q[i] == 0xFFFFFF, "icon with halftone: " .. q[i])
  if q[i] == 0xFFFFFF then cheios = cheios + 1 end
end end end
assert(cheios > 0, "stroke disappeared")
-- text over a small icon: the letter stays on the flat background
local over = canvas("<div></div><span style='position:absolute;left:0;top:0;color:#fff'>Sear</span>", function() return 1 end)
assert(over.ch[1][1] == "S" and not over.sub[1][1] and over.bg[1][1] == 0, "icon under the text")
print("IMGQ OK")
