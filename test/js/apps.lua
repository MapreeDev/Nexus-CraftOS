-- TodoMVC de verdade no simulador: digitar, Enter, marcar e filtrar.
-- usa copias em test/cache/todomvc/<app>/ (fora do git); sem copia, o app e pulado.
--   curl -o test/cache/todomvc/<app>/<arquivo> https://todomvc.com/examples/<app>/dist/<arquivo>
_ENV = _ENV or _G
if jit then jit.off() end
local APPS = {"javascript-es5", "jquery", "react", "preact", "vue"}
local app = arg and arg[1]
local DIR = "test/cache/todomvc/"
if not app then
  local ran = 0
  for _, a in ipairs(APPS) do
    local f = io.open(DIR .. a .. "/index.html")
    if f then
      f:close() ran = ran + 1
      local r = os.execute((arg[-2] and arg[-2] ~= "" and arg[-2] or "luajit") .. " test/js/apps.lua " .. a)
      if r ~= 0 and r ~= true then print("falhou: " .. a) os.exit(1) end
    else print(a .. ": sem copia em test/cache, pulado") end
  end
  print(ran > 0 and "APPS OK" or "APPS OK (pulado: sem cache)")
  return
end

-- o CC tem bit32; o luajit so tem bit
if not bit32 then
  local b = require("bit")
  bit32 = {}
  for _, k in ipairs{"band", "bor", "bxor", "bnot", "lshift", "rshift", "arshift"} do bit32[k] = function(...) return b[k](...) % 4294967296 end end
end
dofile("test/sim.lua")
local base = "https://todomvc.test/" .. app .. "/"
http.get = function(o)
  local path = o.url:sub(1, #base) == base and o.url:sub(#base + 1):gsub("[?#].*", "") or nil
  local f = path and io.open(DIR .. app .. "/" .. (path == "" and "index.html" or path), "rb")
  local b = f and f:read("*a") or ""
  if f then f:close() end
  local kind = (path == "" and "text/html") or path and path:find("css$") and "text/css" or "text/javascript"
  return {getResponseHeaders = function() return {["Content-Type"] = kind} end,
    readAll = function() return b end, getResponseCode = function() return f and 200 or 404 end, close = function() end}
end
local log = {}
fs.open = function(p) return {write = function(s) if p:find("js.log", 1, true) then log[#log + 1] = s end end, close = function() end} end
MON = nil MONS.right = nil
PC.w, PC.h = 80, 40
local function screen()
  local t = {}
  for y = 1, PC.h do t[#t + 1] = PC.rows[y] and PC.rows[y][1] or "" end
  return table.concat(t, "\n")
end
local function fail(what) print(table.concat(log, "\n", 1, math.min(#log, 8))) error("falhou: " .. app .. ": " .. what .. (os.getenv("SHOW") and "" or "\n" .. screen()), 0) end
local function find(word)
  for y = 1, PC.h do local x = PC.rows[y] and PC.rows[y][1]:find(word, 1, true) if x then return x, y end end
end
local function has(word) return find(word) ~= nil end
local function click(x, y) Q[#Q + 1] = {"mouse_click", 1, x, y} end
local function tap(word) local x, y = find(word) if not x then fail("nao achei " .. word) end click(x, y) end
local function type_(text)
  for c in text:gmatch(".") do Q[#Q + 1] = {"char", c} end
  Q[#Q + 1] = {"key", "enter"}
end
local function add(text)
  local x, y = find("What needs")
  if not x then fail("sem o campo") end
  click(x, y) type_(text)
end
-- a caixa de marcar fica a esquerda do titulo
local function toggle(title)
  local x, y = find(title)
  if not x then fail("nao achei " .. title) end
  click(math.max(1, x - tonumber(os.getenv("DX") or 5)), y)
end
local function expect(yes, no)
  for _, w in ipairs(yes) do if not has(w) then fail("devia mostrar " .. w) end end
  for _, w in ipairs(no or {}) do if has(w) then fail("nao devia mostrar " .. w) end end
end
local t0, mark, times = os.clock(), nil, {}
local steps = {
  function() times.load = mark - t0 expect{"What needs"} add("comprar leite") end,
  function() expect{"comprar leite", "1 item left"} add("lavar carro") end,
  function() expect{"comprar leite", "lavar carro", "2 items left"} toggle("comprar leite") end,
  function() expect{"comprar leite", "1 item left"} tap("Active") end,
  function() expect({"lavar carro"}, {"comprar leite"}) tap("Completed") end,
  function() expect({"comprar leite"}, {"lavar carro"}) tap("All") end,
  function() expect{"comprar leite", "lavar carro"} end,
}
local n, acted = 0, t0
function IDLE()
  if #Q > 0 then return table.remove(Q, 1) end
  -- espera a pagina assentar (scripts, timers e o intervalo minimo de redesenho)
  if not mark then
    mark = os.clock()
    if n > 1 then times[#times + 1] = mark - acted end
  end
  if os.clock() - mark < (n == 0 and 0.4 or 0.35) then return {"nada"} end
  n = n + 1
  if os.getenv("SHOW") then print("--- passo " .. n) print((screen():gsub("\n%s*\n", "\n"))) end
  if not steps[n] then return nil end
  steps[n]()
  mark, acted = nil, os.clock()
  return table.remove(Q, 1) or {"nada"}
end
local ok, err = pcall(assert(loadfile("/nexus/web.lua")), base)
if not ok then print(tostring(err)) for i = 1, math.min(#log, 8) do print(log[i]) end os.exit(1) end
if n <= #steps then print("falhou: " .. app .. ": parou cedo") os.exit(1) end
local worst = 0
for _, t in ipairs(times) do worst = math.max(worst, t) end
print(("%s: ok, carga %.2f s, pior interacao %.2f s"):format(app, times.load, worst))
