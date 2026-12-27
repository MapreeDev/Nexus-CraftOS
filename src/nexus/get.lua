-- parts of Nexus that only some use: downloaded the first time they are asked for, always at the same
-- installed version. Also used by install.lua (the list of parts and how the code is written).
local DIR = NEXUS_DIR or "/nexus" -- set by the launcher: the installation may be on a disk
local ROOT = DIR:gsub("/nexus$", "")
local M = {MANIFEST = DIR .. "/manifest"}
local texts -- loaded on first message: the installer reads this file before there is anything on disk
local function t(key, args)
  texts = texts or assert(loadfile(DIR .. "/i18n.lua", nil, _ENV))(DIR)
  return texts.t(key, args)
end
-- has: if one of these is already on disk, the part is in use and the update keeps it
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

-- parts a file belongs to; none = core
function M.parts(file)
  local out = {}
  for key, part in pairs(M.PARTS) do
    for _, pattern in ipairs(part) do
      if file:find(pattern) then out[key] = true end
    end
  end
  return out
end

-- checksum of the text as published: tells whether the file is still the installed version's
function M.hash(s)
  local h = 7
  for i = 1, #s, 4096 do
    local bytes = {s:byte(i, i + 4095)}
    for j = 1, #bytes do h = (h * 65599 + bytes[j]) % 2147483629 end
  end
  return #s .. ":" .. string.format("%.0f", h)
end

-- the computer's disk is small: strips indentation, spaces and comments. Line breaks stay, so
-- errors point to the line of the original code
function M.slim(text)
  local out, n, last, space, i, len = {}, 0, "", false, 1, #text
  local function add(token)
    -- only the space that separates two words, or that would join two signs into a third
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

---------------------------------------------------------------- on demand
local function read(path)
  local ok, text = pcall(function()
    local f = fs.open(path, "r")
    local s = f.readAll()
    f.close()
    return s
  end)
  if ok then return text end
end

local function write(path, data)
  local f = assert(fs.open(path, "wb"))
  local ok, e = pcall(f.write, data)
  pcall(f.close)
  if not ok then error(e, 0) end
end

local function readManifest()
  local text = read(M.MANIFEST)
  if not text then return nil end
  local base, hashes = nil, {}
  for name, value in text:gmatch("(%S+) ?([^\n]*)") do
    if name == "base" then base = value else hashes[name] = value end
  end
  return base, hashes
end

-- text of the published file, or nil; the second value says the server answered that it does not exist
local function fetch(url)
  local r, _, gone = http.get({url = url, binary = true})
  if not r then return nil, gone ~= nil and (not gone.getResponseCode or gone.getResponseCode() == 404) end
  local body = r.readAll()
  r.close()
  return body
end

-- the published version changed: the installer updates everything, with the requested part included
local function update(base, key)
  local script = fetch((base:gsub("src/$", "")) .. "install.lua")
  if not script then return nil, t("get.no_network_update") end
  local ok, e = pcall(assert(load(script, "@install.lua", "t", _ENV)), base, key)
  if not ok then return nil, tostring(e) end
  return "updated"
end

---------------------------------------------------------------- room on a full disk
-- the parts each running program uses, by its environment: only in memory, so a restart starts clean
local env = _ENV or getfenv()
local G = env._G or _G
local function holders()
  G.__nexus_parts = G.__nexus_parts or setmetatable({}, {__mode = "k"})
  return G.__nexus_parts
end

-- the program that asked for parts ends: they are free to go
function M.release() holders()[env] = nil end

-- runs a command and ends its marks, also when it stops on an error or Ctrl+T
function M.run(command, ...)
  local ok, result = pcall(command, ...)
  M.release()
  if not ok then error(result, 0) end
  return result
end

-- marks the part as in use and notes the order of use, the oldest first
local function use(key)
  local mine = holders()[env] or {}
  holders()[env], mine[key] = mine, true
  local order, last = {}, read(DIR .. "/used") or ""
  if last:match("%S+$") == key then return end
  for other in last:gmatch("%S+") do
    if other ~= key then order[#order + 1] = other end
  end
  order[#order + 1] = key
  pcall(write, DIR .. "/used", table.concat(order, " ")) -- a full disk loses only the order
end

-- what can leave the installation at root to make room, the least recently used first: {part=, files=}.
-- Only files of `names` (the manifest) that no part in use needs: those of `keep`, of running programs
-- and of the services of config.json. A shared file leaves with the part used last
function M.removable(root, names, keep)
  local dir = root .. "/nexus"
  for _, mine in pairs(holders()) do
    for key in pairs(mine) do keep[key] = true end
  end
  local config = read(dir .. "/config.json")
  if config then
    config, keep.node = config:gsub("\\/", "/"), true
    for _, name in ipairs(names) do
      if config:find(name:sub(#"nexus/" + 1), 1, true) then
        for key in pairs(M.parts(name)) do keep[key] = true end
      end
    end
  end
  local rank, i = {}, 0
  for key in (read(dir .. "/used") or ""):gmatch("%S+") do i = i + 1 rank[key] = i end
  local here, installed = {}, {}
  for _, name in ipairs(names) do
    local parts = M.parts(name)
    if next(parts) and fs.exists(root .. "/" .. name) then
      here[#here + 1] = {name = name, parts = parts}
      for key in pairs(parts) do
        if name:find(M.PARTS[key].has) then installed[key] = true end
      end
    end
  end
  local function later(a, b)
    if not b then return true end
    if installed[a] ~= installed[b] then return installed[a] end
    if (rank[a] or 0) ~= (rank[b] or 0) then return (rank[a] or 0) > (rank[b] or 0) end
    return a > b
  end
  local groups, out = {}, {}
  for _, file in ipairs(here) do
    local owner, held = nil, false
    for key in pairs(file.parts) do
      held = held or keep[key]
      if later(key, owner) then owner = key end
    end
    if not held then
      if not groups[owner] then
        groups[owner] = {part = owner, files = {}}
        out[#out + 1] = groups[owner]
      end
      table.insert(groups[owner].files, file.name)
    end
  end
  table.sort(out, function(a, b) return later(b.part, a.part) end)
  return out
end

-- removes unused parts until `bytes` are free, and says what left; nothing leaves if that is not enough
local function makeRoom(names, bytes, say)
  local path = ROOT == "" and "/" or ROOT
  local free = fs.getFreeSpace(path)
  if free >= bytes then return true end
  local groups, could = M.removable(ROOT, names, {["lang_" .. settings.get("nexus.lang", "en")] = true}), free
  for _, group in ipairs(groups) do
    for _, name in ipairs(group.files) do could = could + fs.getSize(ROOT .. "/" .. name) end
  end
  if could < bytes then return false end
  local gone = {}
  for _, group in ipairs(groups) do
    if fs.getFreeSpace(path) >= bytes then break end
    for _, name in ipairs(group.files) do fs.delete(ROOT .. "/" .. name) end
    gone[#gone + 1] = t(M.PARTS[group.part].name)
  end
  say(t("get.freed", {kb = math.floor((fs.getFreeSpace(path) - free) / 1024), parts = table.concat(gone, ", ")}))
  return fs.getFreeSpace(path) >= bytes
end

-- true (already there or downloaded), "updated" (all of Nexus was updated: reload) or nil and the reason
function M.need(key, say)
  local part = M.PARTS[key]
  local base, hashes = readManifest()
  if not base then return true end -- no list (src copied by hand): the files are all there
  use(key)
  say = say or print
  local missing = {}
  for name, hash in pairs(hashes) do
    if M.parts(name)[key] and not fs.exists(ROOT .. "/" .. name) then missing[#missing + 1] = {name = name, hash = hash} end
  end
  if #missing == 0 then return true end
  table.sort(missing, function(a, b) return a.name < b.name end)
  local name = t(part.name)
  say(t("get.downloading", {part = name}))
  local size = 0
  for _, file in ipairs(missing) do
    local body, gone = fetch(base .. file.name)
    if gone or body and M.hash(body) ~= file.hash then return update(base, key) end
    if not body then return nil, t("get.no_network_download", {part = name}) end
    file.data = file.name:find("%.lua$") and M.slim(body) or body
    size = size + #file.data
  end
  local function full()
    return nil, t("get.no_space", {part = name, kb = math.ceil((size + 10000) / 1024)})
  end
  -- only now that the installed version proved downloadable may other parts leave
  local names = {}
  for file in pairs(hashes) do names[#names + 1] = file end
  table.sort(names)
  if not makeRoom(names, size + 10000, say) then return full() end
  -- each file goes in whole (written beside and swapped); if one fails, the ones that went in are removed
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
