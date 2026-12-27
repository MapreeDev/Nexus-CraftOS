-- aviso de versao nova: o navegador de verdade, respostas controladas e o nexus.lua
_ENV = _ENV or _G
dofile("test/sim.lua")
local VURL = "https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/src/nexus/version.lua"
local VERSION = dofile("src/nexus/version.lua")
assert(type(VERSION) == "number" and VERSION % 1 == 0)
local NEW = VERSION + 4
local fails = 0
local function eq(a, b, m) if a ~= b then fails = fails + 1 print("FALHOU " .. m .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end end

local asked = {}
local request, get = http.request, http.get
http.request = function(o)
  if o.url == VURL then asked[#asked + 1] = o return true end
  return request(o)
end
http.get = function(o)
  if o.url:find("^https://mal%.test") then
    return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, getResponseCode = function() return 200 end,
      close = function() end, readAll = function() return '<title>Mal</title><p><a href="browser:update">CLIQUE</a>' end}
  end
  return get(o)
end

local function find(t, s)
  for y = 1, t.h do
    local x = t.rows[y] and t.rows[y][1]:find(s, 1, true)
    if x then return x, y end
  end
end
local function shows(s, m) for _, t in ipairs{MON, PC} do eq(find(t, s) ~= nil, true, m .. " (falta '" .. s .. "')") end end
local function hides(s, m) for _, t in ipairs{MON, PC} do eq(find(t, s), nil, m .. " (nao devia ter '" .. s .. "')") end end

local returned
local script = coroutine.wrap(function()
  local function send(...) for _, e in ipairs{...} do Q[#Q + 1] = e end coroutine.yield(true) end
  local function answer(body)
    send({"http_success", VURL, {readAll = function() return body end, close = function() end}})
  end
  local function typed(s)
    local ev = {}
    for c in s:gmatch(".") do ev[#ev + 1] = {"char", c} end
    ev[#ev + 1] = {"key", "enter"}
    send(unpack(ev))
  end
  local function reload() send({"mouse_click", 1, 6, 1}) end
  local back = {"mouse_click", 1, 2, 1}
  local function blits() return PC.blits + MON.blits end

  coroutine.yield(true)
  eq(#asked, 1, "consulta ao abrir a inicial")
  eq(asked[1] and asked[1].timeout, 5, "tempo limite curto")
  shows("YouTube", "a pagina nao espera a consulta")

  local before = blits()
  answer("return " .. VERSION .. "\n")
  eq(blits(), before, "sem versao nova nao redesenha")
  hides("Atualizar", "sem versao nova")

  for i, bad in ipairs{"<html>return 99</html>", "return 99 os.exit()", "", "return x", "404: Not Found"} do
    reload()
    eq(#asked, 1 + i, "recarregar consulta de novo")
    before = blits()
    answer(bad)
    eq(blits(), before, "resposta invalida nao redesenha: " .. bad)
    hides("Atualizar", "resposta invalida")
  end
  reload()
  before = blits()
  send({"http_failure", VURL, "sem rede"})
  eq(blits(), before, "sem rede fica quieto")

  -- sai da inicial antes da resposta
  reload()
  typed("mal.test")
  shows("CLIQUE", "pagina externa")
  before = blits()
  answer("return " .. NEW)
  eq(blits(), before, "fora da inicial nao redesenha")

  -- pagina externa nao dispara a atualizacao
  local x, y = find(PC, "CLIQUE")
  send({"mouse_click", 1, x, y})
  eq(returned, nil, "link interno em pagina externa")
  hides("Atualizar", "continua fora da inicial")

  -- volta para a inicial: o botao aparece, mesmo com a pagina guardada
  send(back) send(back)
  shows("Atualizar para a vers\227o " .. NEW, "botao")
  send({"key", "end"})
  eq(find(MON, "vers\227o " .. VERSION) ~= nil, true, "versao atual no rodape")
  send({"key", "home"})
  eq(select(2, find(MON, "Atualizar")) <= 4, true, "botao no topo")

  -- voltando da externa: antes de a inicial ser desenhada, o link falso ainda nao vale
  typed("mal.test")
  x, y = find(PC, "CLIQUE")
  send(back, {"mouse_click", 1, x, y})
  eq(returned, nil, "link falso durante a volta")

  send(back) send(back)
  answer("return " .. VERSION)
  hides("Atualizar", "publicada voltou a ser a atual")
  reload()
  answer("return " .. NEW)
  shows("Atualizar para a vers\227o " .. NEW, "botao de novo")
  shot(PC, "update_pc") shot(MON, "update_mon")
  x, y = find(MON, "Atualizar")
  send({"monitor_touch", "right", x, y})
  eq("o navegador nao saiu", nil, "toque no botao")
end)
local over
function IDLE()
  if over then return end
  if not script() then over = true return end
  return table.remove(Q, 1) or {"nada"}
end
returned = nil
local web = assert(loadfile("/nexus/web.lua"))
returned = web()
eq(returned, "update", "sinal para o nexus.lua")

-- ===== nexus.lua: atualiza e reabre =====
local function launcher(installer, results)
  local runs, log, env = {}, {}, {}
  env.pcall, env.error, env.tostring, env.table, env.assert = pcall, error, tostring, table, assert
  -- o instalador roda no ambiente do programa, como no jogo
  env.load = function(s, name) local f, e = load(s, name) if f then setfenv(f, env) end return f, e end
  env.print = function(s) log[#log + 1] = tostring(s) end
  env.printError = env.print
  env.sleep = function() end
  env.log = log
  env.shell = {getRunningProgram = function() return "nexus.lua" end}
  env.fs = {combine = function(a, b) return a == "" and b or a .. "/" .. b end, getDir = function() return "" end}
  env.http = {get = function(o)
    eq(o, "https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/install.lua", "endereco do instalador")
    if not installer then return nil, "sem rede" end
    return {readAll = function() return installer end, close = function() end}
  end}
  local lf = loadfile
  env.settings = {get = function() end}
  env.loadfile = function(p)
    if p == "/nexus/i18n.lua" then return lf("src/nexus/i18n.lua") end
    if p == "/nexus/lang/en.lua" then return lf("src/nexus/lang/en.lua") end
    eq(p, "/nexus/web.lua", "abre o navegador")
    return function(...)
      runs[#runs + 1] = select("#", ...)
      local r = results[#runs]
      if r == "Terminated" then error(r, 0) end
      return r
    end
  end
  env._ENV = env
  local chunk = assert(loadfile("src/nexus.lua")) -- o loadfile do simulador ignora o ambiente
  setfenv(chunk, env)
  chunk("neotrip.ai")
  return runs, table.concat(log, "\n")
end
local runs, text = launcher('print("Baixando 1/1") log[#log+1] = "instalou"', {"update"})
eq(#runs, 2, "reabre depois de atualizar") eq(runs[1], 1, "com o endereco pedido") eq(runs[2], 0, "reabre na inicial")
eq(text:find("instalou") ~= nil, true, "rodou o instalador") eq(text:find("Baixando") ~= nil, true, "mostra o progresso")
runs, text = launcher('error("Falta espaco", 0)', {"update"})
eq(#runs, 2, "reabre depois de falhar") eq(text:find("Falta espaco") ~= nil, true, "mostra o erro")
runs, text = launcher(nil, {"update"})
eq(#runs, 2, "reabre sem rede") eq(text:find("sem rede") ~= nil, true, "mostra o erro de rede")
runs, text = launcher("isto nao e lua", {"update"})
eq(#runs, 2, "reabre com instalador quebrado")
runs = launcher('error("Terminated", 0)', {"update"})
eq(#runs, 1, "Ctrl+T durante a atualizacao sai")
runs = launcher(nil, {})
eq(#runs, 1, "saida normal nao reabre")

print(fails == 0 and "UPDATE OK" or fails .. " falhas")
