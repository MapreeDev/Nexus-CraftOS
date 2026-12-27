-- o instalador grava exatamente o que esta em src/ e nao estraga nada se algo falhar
local function real(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
local disk, order, fail, list, flying, peak, FREE, die
table.unpack = table.unpack or unpack -- o CraftOS tem table.unpack
sleep = function() end
http = {get = function(o)
  local n = o.url:match("^base/(.*)")
  flying = flying + 1
  peak = math.max(peak, flying)
  if coroutine.running() then coroutine.yield() end -- como no jogo: outras tarefas andam
  flying = flying - 1
  if n == fail then return nil, "404" end
  local body = n == "files.txt" and list or real("src/" .. n)
  return {readAll = function() return body end, close = function() end}
end}
parallel = {waitForAll = function(...)
  local cs = {}
  for i, f in ipairs{...} do cs[i] = coroutine.create(f) end
  local alive = true
  while alive do
    alive = false
    for _, c in ipairs(cs) do
      if coroutine.status(c) ~= "dead" then
        local ok, e = coroutine.resume(c)
        if not ok then error(e, 0) end
        alive = true
      end
    end
  end
end}
fs = {exists = function(p) return disk[p] ~= nil end, getSize = function(p) return #disk[p] end, getFreeSpace = function() return FREE end,
  open = function(p)
    if p == die then error("disco", 0) end
    return {write = function(s) disk[p] = s order[#order + 1] = p end, close = function() end}
  end}
local out = print
print = function() end

-- files.txt e a lista exata do que existe em src/
local all, n = {}, 0
for name in io.popen("cd src && find . -type f ! -name files.txt | sed 's|^\\./||' | LC_ALL=C sort"):lines() do all[#all + 1] = name end
local published = real("src/files.txt")
assert(published == table.concat(all, "\n") .. "\n",
  "src/files.txt desatualizado: cd src && find . -type f ! -name files.txt | sed 's|^\\./||' | LC_ALL=C sort > files.txt")

local function run()
  disk, order, flying, peak = {}, {}, 0, 0
  return pcall(assert(loadfile("install.lua")), "base/")
end
local function refused(why)
  local ok, e = run()
  assert(not ok and next(disk) == nil, why)
  return tostring(e)
end
list, FREE = published, 1e6
fail = "nexus/engine/svg.lua"
assert(refused("falha no meio gravou arquivos"):find("svg.lua", 1, true), "erro sem o nome do arquivo")
fail = "files.txt"
refused("sem files.txt gravou")
fail = nil
FREE = 1000
refused("gravou sem espaco")
FREE = 1e6
for _, bad in ipairs{"nexus/../startup.lua", "startup.lua", "/nexus/web.lua", "nexusx.lua", "nexus/a b.lua",
  "nexus/a:b.lua", "nexus\\..\\x", "rom/nexus/x.lua"} do
  list = published .. bad .. "\n"
  assert(refused("aceitou " .. bad):find("files.txt", 1, true), "erro sem explicar: " .. bad)
end
for _, bad in ipairs{"", "nexus.lua\n", "<html>404</html>"} do
  list = bad
  refused("aceitou lista '" .. bad .. "'")
end

list = published
assert(run())
-- gravado sem recuo e sem comentario: mesmo bytecode, com as mesmas linhas nos erros
local before, after = 0, 0
for _, name in ipairs(all) do
  n = n + 1
  local want, got = real("src/" .. name), assert(disk["/" .. name], "faltou " .. name)
  if not name:find("%.lua$") then assert(got == want, "o instalador mudou " .. name)
  else assert(string.dump(assert(load(got, "=x"))) == string.dump(assert(load(want, "=x"))), "o instalador mudou " .. name) end
  before, after = before + #want, after + #got
end
assert(after < before * 0.9, "instalado sem enxugar: " .. after .. " de " .. before)
assert(#order == n and not disk["/files.txt"], "gravou a mais")
assert(order[#order] == "/nexus/version.lua", "version.lua nao foi o ultimo")
assert(peak > 1 and peak <= 8, "downloads em paralelo: " .. peak)

-- instalacao interrompida na gravacao: a versao antiga fica, e o botao volta a aparecer
die = order[math.floor(n / 2)]
assert(not run() and not disk["/nexus/version.lua"], "version.lua gravado antes da hora")
out("INSTALL OK", n .. " arquivos", before .. " -> " .. after .. " bytes")
