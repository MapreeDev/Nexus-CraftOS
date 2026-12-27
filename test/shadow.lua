-- Web Components: arvore de sombra desenhada, slots, estilo isolado e ciclo de vida
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local PAGE = [[<title>Sombra</title><style>body{margin:0;background:#fff;color:#000}div,p{margin:0}
.in{color:#f0f}x-card{display:block}</style>
<div id=dsd><template shadowrootmode=open><style>.in{color:#00f}:host{display:block;color:#f00}::slotted(b){color:#0a0}</style>
<div>sombra <slot name=t>semtitulo</slot></div><div class=in>dentro</div><div><slot>semresto</slot></div><template><p>modelo</p></template></template>
<b slot=t>TITULO</b><span>resto</span></div>
<div class=in>fora</div>
<x-card title=um><i slot=nome>ana</i>corpo</x-card>
<template id=tpl><style>p{color:#0a0}</style><p>molde <slot></slot></p></template>
<x-tpl>clonado</x-tpl>
<div id=log>log:</div>
<script>
var log = [], made
class Card extends HTMLElement {
  static get observedAttributes() { return ['title'] }
  constructor() { super(); this.attachShadow({mode: 'open'}); this.shadowRoot.innerHTML = '<style>:host(.on) h4{color:#f00}h4{margin:0;font-size:12px}</style><h4></h4><slot name=nome>ninguem</slot> <slot></slot><slot name=vazio>reserva</slot><button>ok</button>' }
  connectedCallback() { log.push('ligado') ; this.shadowRoot.querySelector('button').onclick = e => { this.shadowRoot.querySelector('h4').textContent = 'clicado' } }
  attributeChangedCallback(n, old, v) { log.push(n + ':' + old + '>' + v); this.shadowRoot.querySelector('h4').textContent = 'titulo ' + v }
}
customElements.define('x-card', Card)
customElements.define('x-tpl', class extends HTMLElement { connectedCallback() {
  this.attachShadow({mode: 'open'}).appendChild(document.getElementById('tpl').content.cloneNode(true)) } })
const c = document.querySelector('x-card')
c.setAttribute('title', 'dois')
c.className = 'on'
const novo = document.createElement('x-card'); log.push('criado')
document.body.addEventListener('click', e => { document.getElementById('log').textContent = 'alvo ' + e.target.localName })
document.getElementById('log').textContent = log.join(' ') + ' dsd=' + document.getElementById('dsd').shadowRoot.querySelector('.in').textContent + ' fora=' + document.querySelectorAll('h4').length
</script>]]
http.get = function(o)
  return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return PAGE end,
    getResponseCode = function() return 200 end, close = function() end}
end
MON = nil MONS = {}
PC.w, PC.h = 100, 40
local fails = 0
local function eq(a, b, m) if a ~= b then fails = fails + 1 print("FALHOU " .. m .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end end
local function screen()
  local t = {}
  for y = 1, PC.h do t[#t + 1] = PC.rows[y] and PC.rows[y][1] or "" end
  return table.concat(t, "\n")
end
local function find(s)
  for y = 2, PC.h - 1 do local r = PC.rows[y] local x = r and r[1]:find(s, 1, true) if x then return x, y end end
end
local function fg(s)
  local x, y = find(s)
  if not x then return "sumiu" end
  return ("%06x"):format(PC.pal[tonumber(PC.rows[y][2]:sub(x, x), 16) + 1] or 0)
end
local function near(s, r, g, b)
  local v = tonumber(fg(s), 16)
  return v ~= nil and math.abs(math.floor(v / 65536) - r) < 90 and math.abs(math.floor(v / 256) % 256 - g) < 90 and math.abs(v % 256 - b) < 90
end
local start, step = os.clock(), 0
function IDLE()
  if os.clock() - start < 1 then return {"nada"} end
  step = step + 1
  if step == 1 then
    print(screen())
    for _, w in ipairs{"sombra TITULO", "dentro", "resto", "fora", "titulo dois", "ana corpo", "reserva", "molde clonado",
      "title:null>um ligado title:um>dois criado dsd=dentro fora=0"} do eq(find(w) ~= nil, true, "mostra " .. w) end
    for _, w in ipairs{"semtitulo", "semresto", "modelo", "ninguem"} do eq(find(w), nil, "esconde " .. w) end
    eq(near("dentro", 0, 0, 255), true, "estilo da sombra " .. fg("dentro"))
    eq(near("fora", 255, 0, 255), true, "estilo da pagina fora " .. fg("fora"))
    eq(near("sombra", 255, 0, 0), true, ":host herdado " .. fg("sombra"))
    eq(near("TITULO", 0, 170, 0), true, "::slotted " .. fg("TITULO"))
    eq(near("titulo dois", 255, 0, 0), true, ":host(.on) " .. fg("titulo dois"))
    eq(near("molde", 0, 170, 0), true, "estilo do template clonado " .. fg("molde"))
    local x, y = find("ok")
    if x then start = os.clock() return {"mouse_click", 1, x, y} end
  elseif step == 2 then
    print(screen())
    eq(find("clicado") ~= nil, true, "clique dentro da sombra")
    eq(find("alvo x-card") ~= nil, true, "alvo fora da sombra e o hospedeiro")
    return nil
  end
  return {"nada"}
end
assert(pcall(assert(loadfile("/nexus/web.lua")), "https://t.test/"))
if NOTES and NOTES:find("error") then print(NOTES) end
eq(step, 2, "passos")
print(fails == 0 and "SOMBRA OK" or fails .. " falhas")
