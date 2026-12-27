-- background image: background: url() becomes an image request with the right place and size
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
assert(s.bg[4]:sub(5, 5) ~= s.bg[4]:sub(30, 30), "painted inside and not outside")
g = run("background-image:url(\"B.jpg\");background-size:cover")
assert(g.src == "B.jpg" and g.fit == "cover", "cover")
g = run("background:url(x.svg) no-repeat;background-size:16px 24px;background-position:right 0 top 0")
assert(g.w == 16 and g.h == 24, "fixed size")
g = run("background:url(\"data:image/svg+xml,%3Csvg viewBox='0 0 1 1'%3E%3C/svg%3E\") center no-repeat")
assert(g and g.svg == "<svg viewBox='0 0 1 1'></svg>", tostring(g and g.svg))
-- icon sheet (much bigger than the box) does not become a blurred thumbnail
local _, big = run("background:url(sprite.png) -20px -40px", 900, 900)
assert(big.bg[4]:sub(5, 5) == big.bg[4]:sub(30, 30), "sprite stays outside")
-- SVG without background-size uses its width/height; a position-only value centres vertically
g = run("background:url(\"data:image/svg+xml,%3Csvg width='16' height='24' viewBox='0 0 1 1'%3E%3C/svg%3E\") 0 no-repeat")
assert(g.w == 16 and g.h == 24, g.w .. "x" .. g.h)
-- checkbox with opacity:0 (the site draws its own): not shown, but it receives the touch
do
  local p = E.parse{html = "<style>body{margin:0}input{opacity:0;width:40px;height:36px}</style><input type=checkbox><p>x</p>", entities = function(s) return s end, load = function() return {} end}
  local st = E.strip(E.render(p, {cols = 40, rows = 20}), 1, 5, function() end)
  assert(st.ctls[1] and st.ctls[1].ghost and st.ctls[1].x2 == 5, "invisible control stays clickable")
  for y = st.a, st.b do assert(not st.text[y]:find("[", 1, true), "no drawing") end
end
assert(not run("background:#fff"), "no image, no request")
-- inline element (icon beside the link, ornament behind the word) also has a background
local function inline(css, body)
  local p = E.parse{html = "<style>body{margin:0}p{margin:0}span{" .. css .. "}</style><p>" .. body .. "</p>", entities = function(s) return s end, load = function() return {} end}
  local got
  local st = E.strip(E.render(p, {cols = 40, rows = 20}), 1, 5, function(b, W, H, tw, th) got = {src = b.src, w = W, h = H} return nil end)
  return got, st
end
local g, st = inline("background:url(a.png) no-repeat left center/16px 12px;padding:4px 0 4px 24px;height:90px", "um <span>dois</span> tres")
assert(g and g.src == "a.png" and g.w == 16 and g.h == 12, "inline with background requests the image")
assert(st.text[1]:find("um    dois tres", 1, true), "the icon space stays before the text: " .. st.text[1])
assert(not st.text[2]:find("%S"), "does not change the line height")
g = inline("background:url(a.png) no-repeat;padding-right:16px", "x <span></span>")
assert(g, "empty inline with only the icon space")
g, st = inline("background:url(a.png)", ("palavra "):rep(3) .. "<span>" .. ("longa "):rep(12) .. "</span>")
assert(st.text[1]:find("longa", 1, true), "long inline still breaks the line: " .. st.text[1])
print("BGIMG OK")
-- light stroke behind a word stays light: not an icon that vanished into the background
do
  local p = E.parse{html = "<style>body{margin:0;background:#fff}p{margin:0}span{background:url(a.png) 0 0/100% 100%}</style><p><span>palavra</span></p>", entities = function(s) return s end, load = function() return {} end}
  local st = E.strip(E.render(p, {cols = 40, rows = 20}), 1, 1, function(b, W, H, tw, th)
    local px, al = {}, {}
    for i = 1, tw * th do px[i], al[i] = 0xFFF7ED, 1 end
    return {w = tw, h = th, px = px, a = al, exact = true, nw = W, nh = H}
  end)
  for _, v in ipairs(st.palette or st.pal) do local r = math.floor(v / 65536) assert(r > 200 or v == 0, ("darkened the stroke: %06x"):format(v)) end
  print("STROKE OK")
end
-- the ornament behind a heading has its line's height, not a letter's
do
  local p = E.parse{html = "<style>body{margin:0}h2{margin:0;font-size:32px;line-height:48px}span{background:url(a.png) 0 70%/100% .86em}</style><h2><span>ola</span></h2>", entities = function(s) return s end, load = function() return {} end}
  local h
  E.strip(E.render(p, {cols = 40, rows = 20}), 1, 4, function(b, W, H) h = {W, H} end)
  assert(h and h[2] > 24 and h[2] < 30, "stroke height: " .. tostring(h and h[2]))
  print("LINE OK")
end
