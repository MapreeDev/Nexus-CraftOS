-- Nexus: navegador para CraftOS
-- uso: nexus [site ou busca]      Ctrl+T sai
local args = {...}
NEXUS_DIR = "/" .. fs.combine(fs.getDir(shell.getRunningProgram()), "nexus") -- here or on a disk
local t = assert(loadfile(NEXUS_DIR .. "/i18n.lua", nil, _ENV))(NEXUS_DIR).t
local INSTALL = "https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/install.lua"

-- roda o instalador publicado; ele baixa tudo antes de gravar
local function update()
  print(t("launcher.updating"))
  local r, err = http.get(INSTALL)
  if not r then error(t("launcher.no_installer", {err = tostring(err)}), 0) end
  local src = r.readAll()
  r.close()
  assert(load(src, "@install.lua", "t", _ENV))()
end

local tries = 0
while tries < 5 do
  local f, err = loadfile(NEXUS_DIR .. "/web.lua", nil, _ENV)
  if not f then printError(err) return end
  local ok, e = pcall(f, table.unpack(args))
  if e == "Terminated" or ok and e ~= "update" and e ~= "reopen" then return end
  if e == "reopen" then -- ja atualizado: so abrir de novo
    args = {}
  elseif ok then -- botao "Atualizar" da pagina inicial
    args = {}
    local done, why = pcall(update)
    if why == "Terminated" then return end
    if not done then
      printError(why)
      print(t("launcher.keeping_installed"))
      sleep(3)
    end
  else
    tries = tries + 1
    printError(e)
    print(t("launcher.reopening"))
    sleep(3)
  end
end
