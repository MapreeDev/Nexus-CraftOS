-- instala ou atualiza o Nexus neste computador
-- wget run https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/install.lua
local BASE = (...) or "https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/src/"
local VERSION = "nexus/version.lua"

local function download(name)
  local r, err = http.get({url = BASE .. name, binary = true})
  if not r then error("Falhou: " .. name .. " (" .. tostring(err) .. ")", 0) end
  local body = r.readAll()
  r.close()
  return body
end

-- a lista de arquivos vem de src/files.txt; so entram caminhos dentro do Nexus
local FILES, versioned = {}, false
for name in download("files.txt"):gmatch("[^\r\n]+") do
  if not (name == "node.lua" or name:match("^nexus[%./][%w%._/%-]*$")) or name:find("..", 1, true) then
    error("files.txt: caminho recusado: " .. name, 0)
  end
  if name == VERSION then versioned = true else FILES[#FILES + 1] = name end
end
if not versioned then error("files.txt incompleto", 0) end
FILES[#FILES + 1] = VERSION -- por ultimo: instalacao interrompida continua oferecendo a atualizacao

-- baixa tudo (ate 8 de uma vez) antes de gravar: uma falha no meio nao estraga a versao instalada
local got, size, old, nxt = {}, 0, 0, 0
local function worker()
  while nxt < #FILES do
    nxt = nxt + 1
    local i = nxt
    print(("Baixando %d/%d %s"):format(i, #FILES, FILES[i]))
    got[i] = download(FILES[i])
  end
end
local workers = {}
for i = 1, 8 do workers[i] = worker end
parallel.waitForAll(table.unpack(workers))
for i, name in ipairs(FILES) do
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
