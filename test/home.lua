-- pagina inicial: tudo a vista, sem rolar, no computador e no monitor; a barra de busca abre a barra de endereco
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
http.get = function() return nil, "sem rede" end
http.request = function() return true end
local WANT = {"Nexus", "Buscar ou abrir um site", "V\237deo", "Arquivos", "NexusNet", "Doom", "YouTube", "Wikip\233dia", "NeoTrip", "Minecraft Wiki", "CC: Tweaked", "Hacker News", "DuckDuckGo"}
local function text(m) local r = {} for y = 2, m.h - 1 do r[y - 1] = m.rows[y] and m.rows[y][1] or "" end return table.concat(r, "\n") end
local function find(m, w) for y = 2, m.h - 1 do local x = m.rows[y] and m.rows[y][1]:find(w, 1, true) if x then return x, y end end end
MON = nil MONS.right.w, MONS.right.h = 164, 52 PC.w, PC.h = 51, 19
local n, t = 0, os.clock()
local steps = {
  function()
    for name, m in pairs{computador = PC, monitor = MONS.right} do
      for i, w in ipairs(WANT) do if not (i == 1) then assert(find(m, w), "falhou: " .. w .. " fora da vista no " .. name .. "\n" .. text(m)) end end
      shot(m, "home-" .. name)
    end
    local x, y = find(PC, "Buscar ou")
    Q[#Q + 1] = {"mouse_click", 1, x + 2, y} end,
  function() for c in ("abc"):gmatch(".") do Q[#Q + 1] = {"char", c} end end,
  function() assert(PC.rows[1][1]:find("abc", 1, true), "falhou: a busca nao abriu a barra: " .. PC.rows[1][1])
    local x, y = find(PC, "Doom")
    Q[#Q + 1] = {"mouse_click", 1, x + 1, y} end,
  function() -- sem relay: volta para a pagina inteira e diz o motivo
    assert(PC.rows[PC.h][1]:find("Doom precisa do nexus-relay", 1, true), "falhou: sem o motivo do Doom: " .. PC.rows[PC.h][1])
    for name, m in pairs{computador = PC, monitor = MONS.right} do assert(find(m, "YouTube"), "falhou: a pagina nao voltou no " .. name) end end,
}
function IDLE()
  if #Q > 0 then return table.remove(Q, 1) end
  if os.clock() - t < 0.4 then return {"nada"} end
  n, t = n + 1, os.clock()
  if not steps[n] then return nil end
  steps[n]()
  return table.remove(Q, 1) or {"nada"}
end
assert(loadfile("/nexus/web.lua"))()
assert(n > #steps, "falhou: parou cedo")
print("HOME OK")
