-- focus: outline and box-shadow become a ring around; link underline goes on the line below, if it is free
dofile("test/env.lua")
colors = {}
local E = assert(loadfile("src/nexus/engine/init.lua"))("src/nexus/engine")
local function page(css, body)
  local p = E.parse{html = "<style>body{margin:0;background:#fff}p{margin:0}" .. css .. "</style>" .. body, entities = function(s) return s end, load = function() return {} end}
  return p, E.render(p, {cols = 30, rows = 12})
end
local function find(n, id) for _, c in ipairs(n.children or {}) do if c.tag then if c.attrs.id == id then return c end local r = find(c, id) if r then return r end end end end
local function rows(pg) return E.strip(pg, 1, pg.h, function() end) end
local function marks(t) local n = 0 for i = 1, #(t or "") do local b = t:byte(i) if b >= 128 and b < 160 then n = n + 1 end end return n end
local BODY = "<div style='height:12px'></div><p style='padding-left:16px'><a id=a href=/x>ir</a></p><div style='height:12px'></div><p>fim</p>"
for _, css in ipairs{"a:focus{outline:2px solid #f00}", "a:focus-visible{box-shadow:0 0 0 3px rgb(255 0 0)}", "a:focus{box-shadow:0 0 #0000, 0 0 0 2px #f00}"} do
  local p, pg = page("a{text-decoration:none}" .. css, BODY)
  local st = rows(pg)
  assert(marks(st.text[1]) + marks(st.text[3]) == 0, "no focus, no ring: " .. css)
  E.state(p, {pg}, {focus = find(p.root, "a"), visible = true})
  st = rows(pg)
  assert(marks(st.text[1]) >= 2 and marks(st.text[3]) >= 2 and marks(st.text[2]) >= 2, "ring on top, sides and bottom: " .. css)
  assert(st.text[2]:find("ir", 1, true), "the text stays")
  E.state(p, {pg}, {})
  st = rows(pg)
  assert(marks(st.text[1]) + marks(st.text[3]) == 0, "ring leaves with focus: " .. css)
end
-- box-shadow without focus (card) stays as before
local _, pg = page("div{box-shadow:0 0 0 2px #f00}", "<div style='height:12px'></div><div style='margin-left:16px'>x</div><div style='height:12px'></div>")
assert(marks(rows(pg).text[1]) == 0, "card without focus")
-- underline: browser link, free line below
_, pg = page("", "<p><a href=/x>link</a> nao</p><div style='height:12px'></div><p>fim</p>")
local st = rows(pg)
assert(marks(st.text[2]) == 4 and st.text[2]:sub(5, 5) == " ", "underlines only the link: " .. marks(st.text[2]))
-- with text on the line below it underlines nothing; text-decoration:none removes it
_, pg = page("", "<p><a href=/x>link</a></p><p>a b</p>")
assert(marks(rows(pg).text[2]) == 0, "line below occupied")
_, pg = page("a{text-decoration:none}", "<p><a href=/x>link</a></p><div style='height:12px'></div>")
assert(marks(rows(pg).text[2]) == 0, "none")
-- the Tailwind reset (text-decoration:inherit) and values with more than one word
for _, css in ipairs{"a{text-decoration:inherit}", "a{text-decoration:initial}", "@layer base{a{text-decoration:inherit}}"} do
  _, pg = page(css, "<p><a href=/x>link</a></p><div style='height:12px'></div><p>fim</p>")
  assert(marks(rows(pg).text[2]) == 0, css)
end
_, pg = page("a{text-decoration:underline dotted red}", "<p><a href=/x>link</a></p><div style='height:12px'></div><p>fim</p>")
assert(marks(rows(pg).text[2]) == 4, "underline dotted")
-- on focus
local p
p, pg = page("a{text-decoration:none}a:focus{text-decoration:underline}", "<p><a id=a href=/x>link</a></p><div style='height:12px'></div>")
E.state(p, {pg}, {focus = find(p.root, "a")})
assert(marks(rows(pg).text[2]) == 4, "underline on focus")
print("FOCUS OK")
