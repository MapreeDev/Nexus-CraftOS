-- instala ou atualiza o Nexus neste computador
-- wget run https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/install.lua
local BASE = (...) or "https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/src/"
local FILES = {
  "nexus.lua", "nexus/web.lua", "nexus/webnet.lua", "nexus/tv.lua",
  "nexus/engine/init.lua", "nexus/engine/dom.lua", "nexus/engine/value.lua", "nexus/engine/css.lua", "nexus/engine/ua.lua",
  "nexus/engine/layout.lua", "nexus/engine/paint.lua", "nexus/engine/image.lua", "nexus/engine/svg.lua",
}
-- baixa tudo antes de gravar: uma falha no meio nao estraga a versao instalada
local got, size, old = {}, 0, 0
for i, name in ipairs(FILES) do
  print(("Baixando %d/%d %s"):format(i, #FILES, name))
  local r, err = http.get({url = BASE .. name, binary = true})
  if not r then error("Falhou: " .. name .. " (" .. tostring(err) .. ")", 0) end
  got[i] = r.readAll()
  r.close()
  size = size + #got[i]
  if fs.exists("/" .. name) then old = old + fs.getSize("/" .. name) end
end
if fs.getFreeSpace("/") + old < size + 10000 then
  error(("Falta espaco: precisa de %d KB livres"):format(math.ceil((size + 10000 - old) / 1024)), 0)
end
for i, name in ipairs(FILES) do
  local f = assert(fs.open("/" .. name, "wb"))
  f.write(got[i])
  f.close()
end
print("Pronto! Digite: nexus")
