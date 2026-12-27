-- o otimizador nao pode mudar o comportamento: programas aleatorios (test/js/fuzz.js) contra a saida do Node,
-- e a forma do codigo que ele promete gerar
_ENV = _ENV or _G
if jit then jit.off() end
bit32 = bit32 or bit
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
local function engine() return assert(loadfile("src/nexus/js/init.lua"))("src/nexus/js") end
local failed = 0
local function check(ok, msg) if not ok then failed = failed + 1 print("falhou: " .. msg) end end

for i = 1, 6 do
  local name = "test/js/opt/fuzz" .. i
  local R, out = engine(), {}
  R.log = function(_, text) out[#out + 1] = text end
  local ok, err = R.run(read(name .. ".js"), "fuzz" .. i .. ".js")
  if not ok then out[#out + 1] = "!! " .. tostring(err) end
  local got, want = table.concat(out, "\n") .. "\n", read(name .. ".out")
  if got ~= want then
    local a, b = got:gmatch("[^\n]*"), want:gmatch("[^\n]*")
    local n = 0
    repeat n = n + 1 local x, y = a(), b() until x ~= y or not x
    a, b = got:gmatch("[^\n]*"), want:gmatch("[^\n]*")
    for _ = 1, n - 1 do a() b() end
    check(false, ("fuzz%d linha %d: saiu %s, Node diz %s"):format(i, n, tostring(a()), tostring(b())))
  end
end

-- o Lua gerado para uma fonte, ja carregado
local function lua(src)
  local R, seen = engine(), {}
  R.compile(src, "t")
  for _, text in pairs(R.sources) do seen[#seen + 1] = text end
  return table.concat(seen, "\n")
end

-- texto imprimivel vai como esta: "\097" para cada letra quadruplicava o Lua gerado
local plain = "abc XYZ 019 []^_`{|}~ !#$%&'()*+,-./:;<=>?@"
check(lua("var s = '" .. plain:gsub("'", "\\'") .. "';"):find('"' .. plain .. '"', 1, true), "texto escapado sem precisar")

-- funcao que talvez nunca rode nao e gerada na carga (V8: preparser): so na primeira chamada
local later = lua("function soma(lista) { var t = 0; for (var i = 0; i < lista.length; i++) t += lista[i].preco; return t }")
check(not later:find("preco", 1, true), "corpo de funcao gerado antes da chamada")

print(failed == 0 and "OPT OK" or "OPT falhas: " .. failed)
