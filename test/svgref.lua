-- SVG: <use> of external sheet, gradient, clipPath, mask and dashed stroke
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local E = assert(loadfile("src/nexus/engine/init.lua"))("src/nexus/engine")
local function draw(body, n, head)
  return E.decode(('<svg viewBox="0 0 24 24"%s>%s</svg>'):format(head or "", body), 24, 24, n or 6, n or 6, {0, 0, 0, 1})
end
local function ink(im)
  if not im then return "none" end
  local rows = {}
  for y = 0, im.h - 1 do
    local r = ""
    for x = 1, im.w do r = r .. (im.a[y * im.w + x] > 0.4 and "#" or ".") end
    rows[#rows + 1] = r
  end
  return table.concat(rows, "/")
end
local function is(got, want, name) assert(got == want, name .. ": " .. got .. " instead of " .. want) end
local full = '<rect width="24" height="24" fill="#f00"/>'
-- gradient: single quotes and stops inherited through href
local im = draw("<linearGradient id='a'><stop stop-color='#ff0000'/><stop stop-color='#0000ff'/></linearGradient><linearGradient id='b' href='#a'></linearGradient><rect width='24' height='24' fill='url(#b)'/>")
is(("%06x"):format(im and im.px[1] or 0), "800080", "inherited gradient")
-- clipPath: only the top half; on the group and on the drawing
local half = '<clipPath id="c"><rect width="24" height="12"/></clipPath>'
is(ink(draw(half .. '<g clip-path="url(#c)">' .. full .. '</g>', 4)), "####/####/..../....", "clipPath on group")
is(ink(draw('<defs>' .. half .. '</defs><rect width="24" height="24" style="clip-path:url(#c)"/>', 4)), "####/####/..../....", "clipPath in style")
-- mask: white shows, black disappears
local mask = '<mask id="m"><rect width="24" height="24" fill="white"/><rect x="12" width="12" height="24" fill="black"/></mask>'
is(ink(draw(mask .. '<rect width="24" height="24" mask="url(#m)"/>', 4)), "##../##../##../##..", "mask")
-- dashes that show: half yes, half no; tiny ones become a solid line
local line = '<path d="M0 12h24" stroke="#000" stroke-width="8" stroke-dasharray="%s" stroke-dashoffset="%s"/>'
local function row(a, o) return ink(draw(line:format(a, o or 0), 6)):match("^[^/]*/[^/]*/([^/]*)") or "......" end
is(row("8 8"), "##..##", "dasharray")
is(row("8", 8), "..##..", "dashoffset")
is(row("1 1"), "######", "dash smaller than a dot")
is(row("24", 24), "......", "line not yet drawn")
-- <use> from another file: the drawing fetches the sheet and takes only what it uses
local sheet = [[<svg xmlns="http://www.w3.org/2000/svg"><symbol id="outro" viewBox="0 0 10 10"><rect width="10" height="10" fill="#00f"/></symbol><symbol id="box" viewBox="0 0 10 10"><rect width="10" height="5" fill="#ff0000"/></symbol></svg>]]
local use = '<svg width="24" height="24"><use href="/sprite.svg#box"></use></svg>'
is(E.S.external(use), "/sprite.svg", "cited file")
assert(not E.S.external('<svg><use href="#a"/></svg>'), "internal reference is not external")
local whole = E.S.sprite(use, sheet)
assert(not whole:find("outro", 1, true), "only what is used")
is(ink(E.decode(whole, 24, 24, 4, 4, {0, 0, 0, 1})), "####/####/..../....", "external use")
-- on screen: the browser requests the file and draws it
local asked = {}
http.get = function(o)
  asked[#asked + 1] = o.url
  local b = o.url:find("sprite") and sheet or '<title>S</title><style>body{margin:0;background:#fff}svg{width:64px;height:48px}</style>' .. use
  return {getResponseHeaders = function() return {["Content-Type"] = o.url:find("sprite") and "image/svg+xml" or "text/html"} end,
    readAll = function() return b end, getResponseCode = function() return 200 end, close = function() end}
end
MON = nil MONS = {}
local start, red = os.clock(), false
function IDLE()
  if os.clock() - start < 1 then return {"nada"} end
  for y = 2, PC.h - 1 do
    for i = 1, PC.w do
      for _, plane in ipairs{2, 3} do
        local c = PC.pal[tonumber(PC.rows[y][plane]:sub(i, i), 16) + 1] or 0
        if math.floor(c / 65536) > 200 and c % 65536 < 0x6000 then red = true end
      end
    end
  end
end
assert(pcall(assert(loadfile("/nexus/web.lua")), "https://t.test/p/"))
assert(table.concat(asked, " "):find("https://t.test/sprite.svg", 1, true), "requests the sheet: " .. table.concat(asked, " "))
assert(red, "draws the symbol")
print("SVGREF OK")
