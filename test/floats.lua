-- flutuante com medida quebrada (Wikipedia): o texto desce para baixo dele e o layout termina
dofile("test/env.lua")
if jit then jit.off() end
colors = {}
local E = assert(loadfile("src/nexus/engine/init.lua"))("src/nexus/engine")
local steps = 0
debug.sethook(function() steps = steps + 1 if steps > 400 then error("falhou: o layout nao termina", 0) end end, "", 100000)
for i = 1, 60 do
  steps = 0
  local top, h = i * 0.37, 10 + i * 1.13
  for _, inner in ipairs{"palavra comprida", "<div style='float:left;width:90px;height:9.7px'>x</div>"} do
    local p = E.parse{html = ("<style>body{margin:0}</style><div style='margin-top:%.2fpx;padding-top:0.1px'><div style='float:left;width:150px;height:%.2fpx'></div>%s</div>"):format(top, h, inner),
      entities = function(s) return s end, load = function() return {} end}
    E.render(p, {cols = 20, rows = 10})
  end
end
debug.sethook()
print("FLOATS OK")
