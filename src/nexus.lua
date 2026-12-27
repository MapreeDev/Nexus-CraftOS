-- Nexus: navegador para CraftOS
-- uso: nexus [site ou busca]      Ctrl+T sai
local args = {...}
for try = 1, 5 do
  local f, err = loadfile("/nexus/web.lua", nil, _ENV)
  if not f then printError(err) return end
  local ok, e = pcall(f, table.unpack(args))
  if ok or e == "Terminated" then return end
  printError(e)
  print("Abrindo de novo em 3s (Ctrl+T cancela)")
  sleep(3)
end
