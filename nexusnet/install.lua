-- Instalador do NexusNet: baixa o programa e instala, sem perguntas.
-- Argumento: lab (computador central) ou pc (os outros; e o padrao).
local URL = "https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/nexusnet/nexusnet.lua"
local PATH = "/server/nexusnet.lua"

if not http then error("A API HTTP esta desativada neste servidor.", 0) end
local res, err = http.get(URL)
if not res then error("Nao consegui baixar: " .. tostring(err), 0) end
local text = res.readAll()
res.close()
if not load(text) then error("O download veio incompleto. Tente de novo.", 0) end

fs.makeDir("/server")
local f = assert(fs.open(PATH .. ".part", "w"))
if not pcall(function() f.write(text) f.close() end) then
    fs.delete(PATH .. ".part")
    error("Nao consegui gravar: sem espaco em disco.", 0)
end
if fs.exists(PATH) then fs.delete(PATH) end
fs.move(PATH .. ".part", PATH)
if not shell.run(PATH, "install", ...) then error("A instalacao nao terminou.", 0) end
