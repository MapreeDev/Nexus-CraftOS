-- banco de desempenho do motor: luajit -joff test/js/bench/run.lua [nomes]
-- (mede tambem no Cobalt do jogo, com um main que de loadfile/io/os.clock)
-- imprime compilar e rodar em segundos (melhor de 3) e confere o resultado com o do Node
_ENV = _ENV or _G
if jit then jit.off() end
bit32 = bit32 or bit
local DIR = "test/js/bench/"
local WANT = {arrays = 487152, classes = 1469000, closures = 8676774, constraints = 1523250, numeric = "1.274206094:124882",
  objects = "0.167310034", regexp = 2626880, richards = 30000150, strings = 2703587}
local names = {...}
if #names == 0 then
  for k in pairs(WANT) do names[#names + 1] = k end
  table.sort(names)
end
local engine = assert(loadfile("src/nexus/js/init.lua"))
local tc, tr, bad = 0, 0, 0
for _, name in ipairs(names) do
  local f = assert(io.open(DIR .. name .. ".js", "r"))
  local src = f:read("*a")
  f:close()
  local bc, br = math.huge, math.huge
  for _ = 1, 3 do
    local R = engine("src/nexus/js")
    R.budget = 1e9
    if collectgarbage then collectgarbage() end
    local a = os.clock()
    R.compile(src, name)
    local b = os.clock()
    local ok, v = R.run(src, name)
    local c = os.clock()
    bc, br = math.min(bc, b - a), math.min(br, c - b)
    if not ok or v ~= WANT[name] then
      print("FALHA " .. name .. ": " .. tostring(v)) bad = bad + 1
      break
    end
  end
  tc, tr = tc + bc, tr + br
  print(("%-12s compilar %.3f  rodar %.3f"):format(name, bc, br))
end
print(("total        compilar %.3f  rodar %.3f"):format(tc, tr))
print(bad == 0 and "BENCH OK" or "BENCH com falha")
