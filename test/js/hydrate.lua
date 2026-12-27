-- hydration: the DOM from the server HTML must be what React expects (comments, <svg> with children,
-- head) and hydrateRoot adopts the nodes without error. The real React comes from test/cache/reactdev (without it, only part 1).
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local f = io.open("test/cache/reactdev/framework-76ad44d61c11f057.js")
local framework = f and f:read("*a")
if f then f:close() end
local root = '<div id="root"><div><h1>Oi <!-- -->Ana<!-- -->!</h1><!--$--><p class="a" style="color:red">x &amp; \226\128\156y\226\128\157</p><!--/$-->'
  .. '<svg viewBox="0 0 24 24" width="24" height="24"><path d="M2 2h20v20H2z"></path></svg><input type="checkbox" disabled="" checked=""/><button>cliques <!-- -->0</button></div></div>'
local page = '<title>T</title><meta name="a" content="b">' .. root .. [[<p id="r">-</p><p id="q">-</p>
<script>
var box = document.getElementById('root').firstChild, out = []
function dump(n){ if (n.nodeType === 3) return '"' + n.data + '"'; if (n.nodeType === 8) return '#' + n.data
  var s = n.nodeName; if (n.childNodes.length) s += '(' + Array.prototype.map.call(n.childNodes, dump).join() + ')'; return s }
var svg = box.childNodes[4]
out.push(dump(box.firstChild), box.childNodes[1].data, box.childNodes[3].data, svg.namespaceURI.slice(-3), svg.tagName, svg.firstChild.tagName)
out.push(box.children.length, box.firstChild.textContent, box.firstElementChild.tagName, document.head.firstChild.tagName)
var c = document.createComment('novo'); out.push(c.nodeType, c.cloneNode().nodeValue, box.innerHTML.indexOf('<!--/$-->') > 0)
document.getElementById('r').textContent = out.join(' ')
</script>]]
local react = [[<script src="/framework.js"></script><script>
var mods = {}, cache = {}
self.webpackChunk_N_E.forEach(function(c){ for (var k in c[1]) mods[k] = c[1][k] })
mods[3486] = function(m){ m.exports = {env: {}} }
function need(id){ if (cache[id]) return cache[id].exports; var m = cache[id] = {exports: {}}; mods[id](m, m.exports, need); return m.exports }
need.o = function(o, k){ return Object.prototype.hasOwnProperty.call(o, k) }
var React = need(6540), DOM = need(1247), h = React.createElement
var errors = [], box = document.getElementById('root').firstChild
function walk(n, l){ l.push(n); for (var i = 0; i < n.childNodes.length; i++) walk(n.childNodes[i], l); return l }
var before = walk(box, [])
function App(){ var s = React.useState(0), name = 'Ana'
  React.useEffect(function(){ var after = walk(box, []), same = after.length === before.length && after.every(function(n, i){ return n === before[i] })
    document.getElementById('q').textContent = 'hidratou mesmos=' + same + ' erros=' + errors.length + ' n=' + s[0] + ' ' + errors.join('|') })
  return h('div', null, h('h1', null, 'Oi ', name, '!'),
    h(React.Suspense, {fallback: 'f'}, h('p', {className: 'a', style: {color: 'red'}}, 'x & \u201cy\u201d')),
    h('svg', {viewBox: '0 0 24 24', width: '24', height: '24'}, h('path', {d: 'M2 2h20v20H2z'})),
    h('input', {type: 'checkbox', disabled: true, defaultChecked: true}),
    h('button', {onClick: function(){ s[1](s[0] + 1) }}, 'cliques ', s[0])) }
DOM.hydrateRoot(document.getElementById('root'), h(App), {onRecoverableError: function(e){ errors.push(e.message.slice(0, 80)) }})
</script>]]
if framework then page = page .. react end
http.get = function(o)
  local js = o.url:find("framework")
  local b = js and framework or page
  return {getResponseHeaders = function() return {["Content-Type"] = js and "text/javascript" or "text/html; charset=utf-8"} end,
    readAll = function() return b end, getResponseCode = function() return 200 end, close = function() end}
end
MON = nil MONS.right = nil PC.w, PC.h = 200, 40
local log = {}
fs.open = function(p) return {write = function(s) if p:find("js.log", 1, true) then log[#log + 1] = s end end, close = function() end} end
local function screen() local t = {} for y = 1, PC.h do t[#t + 1] = PC.rows[y] and PC.rows[y][1] or "" end return table.concat(t, "\n") end
local function find(word) for y = 1, PC.h do local x = PC.rows[y] and PC.rows[y][1]:find(word, 1, true) if x then return x, y end end end
local function must(word) assert(find(word), "failed: no " .. word .. "\n" .. screen() .. "\n" .. (log[#log] or "")) end
local n, start = 0, os.clock()
local steps = {
  function()
    must('H1("Oi ",# ,"Ana",# ,"!") $ /$ svg svg path 5 Oi Ana! H1 TITLE 8 novo true')
    if not framework then return end
    must("hidratou mesmos=true erros=0 n=0")
    local x, y = find("cliques") assert(x) Q[#Q + 1] = {"mouse_click", 1, x + 1, y}
  end,
  function() if framework then must("hidratou mesmos=true erros=0 n=1") must("cliques 1") end end,
}
function IDLE()
  if #Q > 0 then return table.remove(Q, 1) end
  if os.clock() - start < 1 then return {"nada"} end
  n, start = n + 1, os.clock()
  if not steps[n] then return nil end
  steps[n]() return table.remove(Q, 1) or {"nada"}
end
assert(loadfile("/nexus/web.lua"))("https://t.test/")
assert(n > #steps, "failed: stopped early")
print(framework and "HYDRATE OK" or "HYDRATE OK (without React from the cache)")
