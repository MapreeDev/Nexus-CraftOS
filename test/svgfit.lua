-- anel pequeno (caixa de marcar do TodoMVC, 10x10 pontos) tem de sair redondo: igual dos quatro lados
dofile("test/env.lua")
colors = {}
local E = assert(loadfile("src/nexus/engine/init.lua"))("src/nexus/engine")
local function ring(vb, w) return E.decode(('<svg viewBox="%s"><circle cx="50" cy="50" r="50" fill="none" stroke="#949494" stroke-width="3"/></svg>'):format(vb), 40, 40, w, w, {0, 0, 0, 1}) end
for _, c in ipairs{{"-10 -18 100 135", 10}, {"-10 -18 100 135", 14}, {"-7 -5 117 112", 9}, {"-3 -3 106 106", 12}} do
  local im = ring(c[1], c[2])
  local w, a = im.w, im.a
  local function at(x, y) return a[y * w + x + 1] end
  local x1, x2, y1, y2 = w, -1, w, -1
  for y = 0, w - 1 do for x = 0, w - 1 do if at(x, y) > 0.3 then x1, x2, y1, y2 = math.min(x1, x), math.max(x2, x), math.min(y1, y), math.max(y2, y) end end end
  assert(x2 - x1 == y2 - y1, ("%s em %d: %dx%d"):format(c[1], w, x2 - x1 + 1, y2 - y1 + 1))
  for y = y1, y2 do for x = x1, x2 do
    assert(math.abs(at(x, y) - at(x1 + x2 - x, y)) < 0.12, ("torto na horizontal %s em %d"):format(c[1], w))
    assert(math.abs(at(x, y) - at(x, y1 + y2 - y)) < 0.12, ("torto na vertical %s em %d"):format(c[1], w))
  end end
  local mid = math.floor((y1 + y2) / 2)
  assert(at(x1, mid) > 0.7 and at(x2, mid) > 0.7, "borda apagada")
end
-- o "certo" dentro do anel tem de aparecer: pelo menos 5 pontos fortes no miolo
local im = E.decode('<svg viewBox="-10 -18 100 135"><path fill="#3EA390" d="M72 25L42 71 27 56l-4 4 20 20 34-52z"/></svg>', 40, 40, 10, 10, {0, 0, 0, 1})
local strong = 0
for i = 1, 100 do if im.a[i] > 0.5 then strong = strong + 1 end end
assert(strong >= 5 and strong <= 10, "certo com " .. strong .. " pontos fortes")
-- campo invisivel nao escreve por cima do desenho
local st = E.strip(E.render(E.parse{html = "<style>body{margin:0}input{opacity:0;position:absolute;width:40px;height:40px}p{margin:0}</style><input type=checkbox><p>abcdef</p>", entities = function(s) return s end, load = function() return {} end}, {cols = 20, rows = 5}), 1, 2, function() end)
assert(st.text[1]:find("abcdef", 1, true), "texto apagado: " .. st.text[1])
print("SVGFIT OK")
