-- JavaScript nas paginas, de ponta a ponta no simulador
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local page = [[<title>JS</title><body>
<p id=n onclick="n++; this.textContent='clicks '+n">clicks 0</p>
<ul id=l></ul>
<input id=t><button id=b onclick="add()">Add</button><ul id=todo></ul>
<p id=f>f</p><p id=s>s</p>
<a id=a href="https://exemplo.test/outra">link</a>
<noscript>SEMJS</noscript>
<script>var n = 0
for (const x of ['um','dois','tres']) { const li = document.createElement('li'); li.textContent = x; document.getElementById('l').appendChild(li) }
function add(){ const li = document.createElement('li'); li.textContent = document.querySelector('#t').value; document.getElementById('todo').append(li) }
fetch('https://exemplo.test/d.json').then(r => r.json()).then(d => { document.getElementById('f').textContent = 'json ' + d.nome })
setTimeout(() => { document.getElementById('s').innerHTML = '<b>timer</b>' }, 10)
document.getElementById('a').addEventListener('click', e => { e.preventDefault(); e.target.textContent = 'preso' })
</script>
<script>while (true) {}</script>
<script>document.body.append('depois')</script>]]
local asked = {}
http.get = function(o)
  asked[#asked + 1] = o.url
  local b = o.url:find("json") and '{"nome":"ok"}' or page
  return {getResponseHeaders = function() return {["Content-Type"] = o.url:find("json") and "application/json" or "text/html"} end,
    readAll = function() return b end, getResponseCode = function() return 200 end, close = function() end}
end
MON = nil MONS.right = nil
local function screen()
  local t = {}
  for y = 1, PC.h do t[#t + 1] = PC.rows[y] and PC.rows[y][1] or "" end
  return table.concat(t, "\n")
end
local function at(word)
  for y = 1, PC.h do local x = PC.rows[y] and PC.rows[y][1]:find(word, 1, true) if x then return x, y end end
  error("falhou: nao achei " .. word .. "\n" .. screen(), 0)
end
local function tap(word) local x, y = at(word) Q[#Q + 1] = {"mouse_click", 1, x, y} end
local start, n = os.clock(), 0
local steps = {
  function() print(screen()) print(("carregou em %.1f s"):format(os.clock() - start))
    for _, w in ipairs{"um", "dois", "tres", "json ok", "timer", "depois"} do at(w) end
    assert(not screen():find("SEMJS"), "falhou: noscript")
    tap("clicks 0") end,
  function() at("clicks 1") tap("link") end,
  function() at("preso") for _, u in ipairs(asked) do assert(not u:find("outra"), "falhou: preventDefault") end
    local x, y = at("Add") Q[#Q + 1] = {"mouse_click", 1, 2, y} Q[#Q + 1] = {"char", "z"} Q[#Q + 1] = {"char", "q"} tap("Add") end,
  function() local c = 0 for _ in screen():gmatch("zq") do c = c + 1 end print(screen()) assert(c >= 2, "falhou: tarefa") end,
}
function IDLE()
  if #Q > 0 then return table.remove(Q, 1) end
  if os.clock() - start < 1 then return {"nada"} end
  n = n + 1
  if not steps[n] then return nil end
  steps[n]()
  return table.remove(Q, 1) or {"nada"}
end
assert(loadfile("/nexus/web.lua"))("https://exemplo.test/")
assert(n > #steps, "falhou: parou cedo")
print("JS OK")
