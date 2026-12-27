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
  if not (name == "node.lua" or name == "doom.lua" or name:match("^nexus[%./][%w%._/%-]*$")) or name:find("..", 1, true) then
    error("files.txt: caminho recusado: " .. name, 0)
  end
  if name == VERSION then versioned = true else FILES[#FILES + 1] = name end
end
if not versioned then error("files.txt incompleto", 0) end
FILES[#FILES + 1] = VERSION -- por ultimo: instalacao interrompida continua oferecendo a atualizacao

-- o disco do computador e pequeno: tira recuo e linhas de comentario, menos dentro de texto longo.
-- a quebra de linha fica, para os erros apontarem a linha do codigo original
local function slim(text)
  local out, close, joined = {}, nil, false
  for line in (text .. "\n"):gmatch("(.-)\n") do
    local from = 1
    if not close and not joined then
      line = line:gsub("^%s+", "")
      if line:find("^%-%-") and not line:find("^%-%-%[=*%[") then line = "" end
    end
    joined = line:sub(-1) == "\\"
    while true do
      if close then
        local _, e = line:find(close, from, true)
        if not e then break end
        close, from = nil, e + 1
      end
      local _, e, eq = line:find("%[(=*)%[", from)
      if not e then break end
      close, from = "]" .. eq .. "]", e + 1
    end
    out[#out + 1] = line
  end
  return (table.concat(out, "\n"):gsub("\n+$", "\n"))
end

-- baixa tudo (ate 8 de uma vez) antes de gravar: uma falha no meio nao estraga a versao instalada
local got, size, old, nxt = {}, 0, 0, 0
local function worker()
  while nxt < #FILES do
    nxt = nxt + 1
    local i = nxt
    print(("Baixando %d/%d %s"):format(i, #FILES, FILES[i]))
    got[i] = download(FILES[i])
    if FILES[i]:find("%.lua$") then got[i] = slim(got[i]) end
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
