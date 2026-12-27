-- script type=module: import estatico, dinamico e relativo, e tetos de tamanho
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local files = {
  [""] = [[<title>M</title><body><p id=a>a</p><p id=b>b</p><p id=c>c</p><p id=d>d</p>
<script type="importmap">{"imports":{"pacote":"/lib/um.js","pasta/":"/lib/"}}</script>
<script type="module">import {nome} from 'pacote'
import dois from 'pasta/dois.js'
import cfg from './cfg.json' with { type: 'json' }
document.getElementById('d').textContent = 'mapa ' + nome + ' ' + dois + cfg.v</script>
<script type="module">import {nome} from './lib/um.js'
document.getElementById('a').textContent = 'estatico ' + nome
import('./lib/dois.js').then(m => { document.getElementById('b').textContent = 'dinamico ' + m.default })</script>
<script type="module" src="grande.js"></script>
<script>document.getElementById('c').textContent = 'fim'</script>]],
  ["lib/um.js"] = "import base from '../base.js'\nexport const nome = 'um ' + base + ' ' + import.meta.url.split('/').pop()",
  ["base.js"] = "export default 'base'",
  ["cfg.json"] = '{"v": 7}',
  ["lib/dois.js"] = "export default 'dois'",
  ["grande.js"] = "//" .. ("x"):rep(500000) .. "\ndocument.getElementById('c').textContent = 'grande'",
}
local asked = {}
http.get = function(o)
  local path = o.url:gsub("^https://mod%.test/", "")
  asked[path] = (asked[path] or 0) + 1
  local b = files[path]
  return {getResponseHeaders = function() return {["Content-Type"] = path == "" and "text/html" or "text/javascript"} end,
    readAll = function() return b or "" end, getResponseCode = function() return b and 200 or 404 end, close = function() end}
end
MON = nil MONS.right = nil
local function screen()
  local t = {}
  for y = 1, PC.h do t[#t + 1] = PC.rows[y] and PC.rows[y][1] or "" end
  return table.concat(t, "\n")
end
local start = os.clock()
function IDLE()
  if os.clock() - start < 1 then return {"nada"} end
  for _, w in ipairs{"estatico um base um.js", "mapa um base um.js dois7", "dinamico dois", "fim", "JavaScript grande demais"} do assert(screen():find(w, 1, true), "falhou: " .. w .. "\n" .. screen()) end
  assert(asked["base.js"] == 1, "falhou: cache")
  print("MODULES OK")
end
assert(loadfile("/nexus/web.lua"))("https://mod.test/")
