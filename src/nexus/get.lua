-- partes do Nexus que so alguns usam: baixadas na primeira vez que sao pedidas, sempre da mesma
-- versao instalada. Usado tambem pelo install.lua (lista das partes e como o codigo e gravado).
local DIR = NEXUS_DIR or "/nexus" -- set by the launcher: the installation may be on a disk
local ROOT = DIR:gsub("/nexus$", "")
local M = {MANIFEST = DIR .. "/manifest"}
local texts -- loaded on first message: the installer reads this file before there is anything on disk
local function t(key, args)
  texts = texts or assert(loadfile(DIR .. "/i18n.lua", nil, _ENV))(DIR)
  return texts.t(key, args)
end
-- has: se um destes ja esta no disco, a parte esta em uso e a atualizacao a mantem
M.PARTS = {
  node = {name = "get.part_node", has = "^nexus/node/", "^nexus/node/", "^nexus/js/", "^nexus/tunnel%.lua$", "^nexus/auth%.lua$"},
  -- the engine comes with Node too; dom.lua is what only a page with scripts needs
  js = {name = "get.part_js", has = "^nexus/js/dom%.lua$", "^nexus/js/"},
  doom = {name = "get.part_doom", has = "^nexus/doom%.lua$", "^nexus/doom%.lua$", "^nexus/tunnel%.lua$", "^nexus/screen%.lua$"},
  gpu = {name = "get.part_gpu", has = "^nexus/gpu%.lua$", "^nexus/gpu%.lua$", "^nexus/webgpu%.lua$", "^nexus/screen%.lua$", "^nexus/tunnel%.lua$"},
  webp = {name = "get.part_webp", has = "^nexus/engine/webp", "^nexus/engine/webp"},
  auth = {name = "get.part_auth", has = "^nexus/auth%.lua$", "^nexus/auth%.lua$"},
  video = {name = "get.part_video", has = "^nexus/tv%.lua$", "^nexus/tv%.lua$"},
  zap = {name = "get.part_zap", has = "^nexus/zap/", "^nexus/zap/"},
  files = {name = "get.part_files", has = "^nexus/files%.lua$", "^nexus/files%.lua$"},
  -- English is the reserve and part of the core; the other language only when chosen
  lang_pt = {name = "get.part_lang_pt", has = "^nexus/lang/pt%.lua$", "^nexus/lang/pt%.lua$"},
}

-- partes a que um arquivo pertence; nenhuma = nucleo
function M.parts(file)
  local out = {}
  for key, part in pairs(M.PARTS) do
    for _, pattern in ipairs(part) do
      if file:find(pattern) then out[key] = true end
    end
  end
  return out
end

-- soma do texto como publicado: diz se o arquivo ainda e o da versao instalada
function M.hash(s)
  local h = 7
  for i = 1, #s, 4096 do
    local bytes = {s:byte(i, i + 4095)}
    for j = 1, #bytes do h = (h * 65599 + bytes[j]) % 2147483629 end
  end
  return #s .. ":" .. string.format("%.0f", h)
end

-- o disco do computador e pequeno: tira recuo, espacos e comentarios. As quebras de linha ficam, para
-- os erros apontarem a linha do codigo original
function M.slim(text)
  local out, n, last, space, i, len = {}, 0, "", false, 1, #text
  local function add(token)
    -- so o espaco que separa duas palavras, ou que juntaria dois sinais num terceiro
    if space and (last:find("[%w_]$") and token:find("^[%w_]")
      or last:sub(-1) == "-" and token:sub(1, 1) == "-"
      or last:sub(-1) == "[" and (token:sub(1, 1) == "[" or token:sub(1, 1) == "=")
      or last:find("^%.?%d") and token:sub(1, 1) == "."
      or last:sub(-1) == "." and token:find("^[%.%d]")) then
      n = n + 1
      out[n] = " "
    end
    n = n + 1
    out[n], last, space = token, token, false
  end
  while i <= len do
    local s, e = text:find("^[ \t\r]+", i)
    if s then space = true
    else
      s, e = text:find("^%.?%d[%w_%.]*", i)
      if not s then s, e = text:find("^[%a_][%w_]*", i) end
      if s then add(text:sub(s, e))
      elseif text:find("^%-%-", i) then
        local _, open, eq = text:find("^%-%-%[(=*)%[", i)
        if open then
          local _, close = text:find("]" .. eq .. "]", open + 1, true)
          e = close or len
          for _ in text:sub(i, e):gmatch("\n") do n = n + 1 out[n] = "\n" end
        else e = (text:find("\n", i, true) or len + 1) - 1 end
        space = true
      else
        local c = text:sub(i, i)
        local _, open, eq = text:find("^%[(=*)%[", i)
        if open then
          local _, close = text:find("]" .. eq .. "]", open + 1, true)
          e = close or len
          add(text:sub(i, e))
        elseif c == '"' or c == "'" then
          local from = i + 1
          while true do
            local at = text:find(c == '"' and '[\\"]' or "[\\']", from)
            if not at then e = len break end
            if text:sub(at, at) == c then e = at break end
            from = at + 2
          end
          add(text:sub(i, e))
        else
          e = i
          if c == "\n" then n = n + 1 out[n], last, space = c, c, false
          else add(c) end
        end
      end
    end
    i = e + 1
  end
  return (table.concat(out):gsub("\n+$", "\n"))
end

---------------------------------------------------------------- sob demanda
local function readManifest()
  local ok, text = pcall(function()
    local f = fs.open(M.MANIFEST, "r")
    local s = f.readAll()
    f.close()
    return s
  end)
  if not ok then return nil end
  local base, hashes = nil, {}
  for name, value in text:gmatch("(%S+) ?([^\n]*)") do
    if name == "base" then base = value else hashes[name] = value end
  end
  return base, hashes
end

-- texto do arquivo publicado, ou nil; o segundo valor diz que o servidor respondeu que ele nao existe
local function fetch(url)
  local r, _, gone = http.get({url = url, binary = true})
  if not r then return nil, gone ~= nil and (not gone.getResponseCode or gone.getResponseCode() == 404) end
  local body = r.readAll()
  r.close()
  return body
end

-- a publicada mudou: o instalador atualiza tudo, ja com a parte pedida
local function update(base, key)
  local script = fetch((base:gsub("src/$", "")) .. "install.lua")
  if not script then return nil, t("get.no_network_update") end
  local ok, e = pcall(assert(load(script, "@install.lua", "t", _ENV)), base, key)
  if not ok then return nil, tostring(e) end
  return "updated"
end

local function write(path, data)
  local f = assert(fs.open(path, "wb"))
  local ok, e = pcall(f.write, data)
  pcall(f.close)
  if not ok then error(e, 0) end
end

-- true (ja estava ou baixou), "updated" (o Nexus inteiro foi atualizado: recarregue) ou nil e o motivo
function M.need(key, say)
  local part = M.PARTS[key]
  local base, hashes = readManifest()
  if not base then return true end -- sem lista (src copiado a mao): os arquivos estao todos ai
  local missing = {}
  for name, hash in pairs(hashes) do
    if M.parts(name)[key] and not fs.exists(ROOT .. "/" .. name) then missing[#missing + 1] = {name = name, hash = hash} end
  end
  if #missing == 0 then return true end
  table.sort(missing, function(a, b) return a.name < b.name end)
  local name = t(part.name)
  ;(say or print)(t("get.downloading", {part = name}))
  local size = 0
  for _, file in ipairs(missing) do
    local body, gone = fetch(base .. file.name)
    if gone or body and M.hash(body) ~= file.hash then return update(base, key) end
    if not body then return nil, t("get.no_network_download", {part = name}) end
    file.data = file.name:find("%.lua$") and M.slim(body) or body
    size = size + #file.data
  end
  local free = fs.getFreeSpace(ROOT == "" and "/" or ROOT)
  local function full()
    return nil, t("get.no_space", {part = name, kb = math.ceil((size + 10000) / 1024)})
  end
  if free < size + 10000 then return full() end
  -- cada arquivo entra inteiro (grava ao lado e troca); se um falhar, saem os que entraram
  for i, file in ipairs(missing) do
    local path = ROOT .. "/" .. file.name
    local ok = pcall(function()
      write(path .. ".new", file.data)
      fs.move(path .. ".new", path)
    end)
    if not ok then
      fs.delete(path .. ".new")
      for j = 1, i - 1 do fs.delete(ROOT .. "/" .. missing[j].name) end
      return full()
    end
  end
  return true
end

return M
