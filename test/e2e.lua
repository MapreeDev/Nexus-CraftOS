-- ponta a ponta: navegador -> relay de verdade -> servidor de midia local (quem sobe tudo e relay/test.sh)
-- uso: luajit test/e2e.lua http://127.0.0.1:RELAY http://media.test:SITE/pagina
dofile("test/sim_tv.lua")
fs = {open = function() return {write = function() end, close = function() end} end}
-- media.test e o site local (127.0.0.1, no jogo, seria o proprio computador)
for _, k in ipairs{"get", "request"} do
  local real = http[k]
  http[k] = function(o, ...)
    if type(o) == "table" then o.url = o.url:gsub("^http://media%.test", "http://127.0.0.1") else o = o:gsub("^http://media%.test", "http://127.0.0.1") end
    return real(o, ...)
  end
end
local relay, page = arg[1], arg[2]
local function all(t) local r = {} for y = 1, t.h do r[#r + 1] = row(t, y) end return table.concat(r, "\n") end
local function img() local r = {} for y = 2, MON.h - 1 do r[#r + 1] = table.concat(MON.rows[y] or {}) end return table.concat(r) end
local first
step(3, function()
  for y = 1, MON.h do
    local x = row(MON, y):find("Tocar", 1, true)
    if x then Q[#Q + 1] = {"monitor_touch", "right", x, y} return end
  end
  error("sem botao de tocar:\n" .. all(MON))
end)
step(1.5, function() assert(row(MON, 1):find("< ", 1, true), "player nao abriu:\n" .. all(MON)) first = img() end)
step(1.5, function()
  assert(img() ~= first, "imagem parada:\n" .. all(MON))
  assert(SPK.heard > 0, "sem som")
  Q[#Q + 1] = {"key", "backspace", false}
end)
step(1, function()
  assert(all(MON):find("Tocar", 1, true), "nao voltou para a pagina:\n" .. all(MON))
  print("E2E OK " .. page)
  os.exit(0)
end)
open_app(relay, page)
error("o navegador saiu antes do fim")
