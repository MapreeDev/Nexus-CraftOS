-- theme button like react.dev's: a top script defines the toggle, matchMedia, navigator and a repeated Object.defineProperty
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local page = [[<html><style>body{background:#ffffff;color:#000}.dark body{background:#23272f;color:#fff}.dark .claro,.escuro{display:none}.dark .escuro{display:block}</style>
<script>(function(){ function set(t){ window.__theme = t; document.documentElement.classList[t === 'dark' ? 'add' : 'remove']('dark') }
var pref = null; try { pref = localStorage.getItem('theme') } catch (e) {}
window.__setPreferredTheme = function(t){ pref = t; set(t); localStorage.setItem('theme', t) }
var q = window.matchMedia('(prefers-color-scheme: dark)'); set(pref || (q.matches ? 'dark' : 'light'))
q.addEventListener('change', function(){})
document.documentElement.classList.add(navigator.platform.includes('Mac') ? 'platform-mac' : 'platform-win') })()</script>
<body><div class=claro><button aria-label="Use Dark Mode">Escurecer</button></div><div class=escuro><button aria-label="Use Light Mode">Clarear</button></div><p id=r>-</p>
<script>"use strict"
var o = {}, r = []
Object.defineProperty(o, "__esModule", {value: !0}); Object.defineProperty(o, "__esModule", {value: !0})
r.push(o.__esModule)
try { Object.defineProperty(o, "__esModule", {value: 1}); r.push("bad") } catch (e) { r.push(e.name) }
try { Object.defineProperty(o, "__esModule", {value: !0, enumerable: true}); r.push("bad") } catch (e) { r.push(e.name) }
var w = {}; Object.defineProperty(w, "x", {value: 1, writable: true}); Object.defineProperty(w, "x", {value: 2}); r.push(w.x)
var g = () => 1, h = {}; Object.defineProperty(h, "y", {get: g}); Object.defineProperty(h, "y", {get: g}); r.push(h.y)
document.getElementById('r').textContent = r.join()
document.querySelectorAll('button').forEach(b => b.addEventListener('click', () => window.__setPreferredTheme(b.getAttribute('aria-label') == 'Use Dark Mode' ? 'dark' : 'light')))</script>]]
http.get = function() return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return page end, getResponseCode = function() return 200 end, close = function() end} end
MON = nil MONS.right = nil PC.w, PC.h = 60, 15
local function find(word) for y = 1, PC.h do local x = PC.rows[y] and PC.rows[y][1]:find(word, 1, true) if x then return x, y end end end
local function tap(word) local x, y = find(word) assert(x, "failed: no " .. word) Q[#Q + 1] = {"mouse_click", 1, x + 1, y} end
local function must(yes, no) assert(find(yes), "failed: expected " .. yes) assert(not find(no), "failed: still has " .. no) end
local n, start = 0, os.clock()
local steps = {
  function() assert(find("true,TypeError,TypeError,2,1"), "failed: defineProperty " .. (PC.rows[5] and PC.rows[5][1] or "")) must("Escurecer", "Clarear") tap("Escurecer") end,
  function() must("Clarear", "Escurecer") tap("Clarear") end,
  function() must("Escurecer", "Clarear") end,
}
function IDLE()
  if #Q > 0 then return table.remove(Q, 1) end
  if os.clock() - start < 0.5 then return {"nada"} end
  n, start = n + 1, os.clock()
  if not steps[n] then return nil end
  steps[n]() return table.remove(Q, 1) or {"nada"}
end
assert(loadfile("/nexus/web.lua"))("https://t.test/")
assert(n > #steps, "failed: stopped early")
print("THEME OK")
