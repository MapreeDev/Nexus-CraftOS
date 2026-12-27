-- o instalador grava exatamente o que esta em src/ e nao estraga nada se faltar arquivo
local disk, fail = {}, nil
local function real(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
sleep = function() end
http = {get = function(o)
  local n = o.url:match("^base/(.*)")
  if n == fail then return nil, "404" end
  return {readAll = function() return real("src/" .. n) end, close = function() end}
end}
fs = {exists = function(p) return disk[p] ~= nil end, getSize = function(p) return #disk[p] end, getFreeSpace = function() return FREE end,
  open = function(p) return {write = function(s) disk[p] = s end, close = function() end} end}
print, out = function() end, print
local function run() return pcall(assert(loadfile("install.lua")), "base/") end
FREE, fail = 1e6, "nexus/engine/svg.lua"
assert(not run() and next(disk) == nil, "falha no meio gravou arquivos")
FREE, fail = 1000, nil
assert(not run() and next(disk) == nil, "gravou sem espaco")
FREE = 1e6
assert(run())
local n = 0
for name in io.popen("cd src && find . -name '*.lua'"):lines() do
  n = n + 1
  assert(disk[name:sub(2)] == real("src/" .. name:sub(3)), "faltou " .. name)
end
out("INSTALL OK", n .. " arquivos")
