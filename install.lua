-- instala ou atualiza o Nexus neste computador
-- wget run https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/install.lua
local BASE, WANT = ... -- WANT: parte sob demanda a incluir (get.lua)
BASE = BASE or "https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/src/"
local VERSION = "nexus/version.lua"

local function download(name)
  local r, err = http.get({url = BASE .. name, binary = true})
  if not r then error("Falhou: " .. name .. " (" .. tostring(err) .. ")", 0) end
  local body = r.readAll()
  r.close()
  return body
end
local function ours(name)
  return (name == "nexus.lua" or name == "node.lua" or name == "doom.lua" or name == "zap.lua" or name:match("^nexus[%./][%w%._/%-]*$")) and not name:find("..", 1, true)
end

-- a lista de arquivos vem de src/files.txt; so entram caminhos dentro do Nexus
local FILES, listed = {}, {}
for name in download("files.txt"):gmatch("[^\r\n]+") do
  if not ours(name) then error("files.txt: caminho recusado: " .. name, 0) end
  listed[name] = true
  if name ~= VERSION then FILES[#FILES + 1] = name end
end
if not (listed[VERSION] and listed["nexus/get.lua"]) then error("files.txt incompleto", 0) end
FILES[#FILES + 1] = VERSION -- por ultimo: instalacao interrompida continua oferecendo a atualizacao

-- quais partes sob demanda este computador ja usa (ou foram pedidas agora)
local G = assert(load(download("nexus/get.lua"), "@get.lua", "t", _ENV))()
local used = {}
if WANT then used[WANT] = true end
used["lang_" .. (settings and settings.get("nexus.lang") == "pt" and "pt" or "en")] = true
for _, name in ipairs(FILES) do
  for key in pairs(G.parts(name)) do
    if name:find(G.PARTS[key].has) and fs.exists("/" .. name) then used[key] = true end
  end
end
local function keep(name)
  local parts = G.parts(name)
  for key in pairs(parts) do
    if used[key] then return true end
  end
  return next(parts) == nil
end

-- baixa tudo (ate 8 de uma vez) antes de gravar: uma falha no meio nao estraga a versao instalada.
-- o que nao fica no disco tambem e baixado, para anotar de que versao e
local got, hashes, nxt = {}, {}, 0
local function worker()
  while nxt < #FILES do
    nxt = nxt + 1
    local i = nxt
    print(("Baixando %d/%d %s"):format(i, #FILES, FILES[i]))
    local body = download(FILES[i])
    if next(G.parts(FILES[i])) then hashes[FILES[i]] = G.hash(body) end
    if keep(FILES[i]) then got[i] = FILES[i]:find("%.lua$") and G.slim(body) or body end
  end
end
local workers = {}
for i = 1, 8 do workers[i] = worker end
parallel.waitForAll(table.unpack(workers))

-- o que o Nexus instalou antes e saiu do projeto
local gone, manifest = {}, {"base " .. BASE}
local f = fs.open(G.MANIFEST, "r")
if f then
  for name in f.readAll():gmatch("([^\n ]+)[^\n]*") do
    if ours(name) and not listed[name] and fs.exists("/" .. name) then gone[#gone + 1] = name end
  end
  f.close()
end
for _, name in ipairs(FILES) do manifest[#manifest + 1] = hashes[name] and name .. " " .. hashes[name] or name end
manifest = table.concat(manifest, "\n") .. "\n"

local size, old = #manifest, 0
local function present(path) return fs.exists(path) and fs.getSize(path) or 0 end
for i, name in ipairs(FILES) do
  if got[i] then size, old = size + #got[i], old + present("/" .. name) end
end
for _, name in ipairs(gone) do old = old + present("/" .. name) end
old = old + present(G.MANIFEST)
if fs.getFreeSpace("/") + old < size + 10000 then
  error(("Falta espaco: precisa de %d KB livres"):format(math.ceil((size + 10000 - old) / 1024)), 0)
end
local function write(path, data)
  local file = fs.open(path, "wb")
  if not (file and pcall(file.write, data) and pcall(file.close)) then
    error("Nao consegui gravar " .. path .. " (disco cheio?). Libere espaco e rode o instalador de novo.", 0)
  end
end
for _, name in ipairs(gone) do fs.delete("/" .. name) end
for i, name in ipairs(FILES) do
  if got[i] then
    if name == VERSION then write(G.MANIFEST, manifest) end
    write("/" .. name, got[i])
  end
end
print("Pronto! Digite: nexus")
