-- installs or updates Nexus, on this computer or on a disk
-- wget run https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/install.lua
-- arguments: [url of src/] [part to include] [--lang en|pt] [--to computer|disk|<mount path>]
local REPO = "https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/src/"
local VERSION = "nexus/version.lua"
local LANGS = {"en", "pt"}

local args, opts, plain = {...}, {}, {}
local n = 1
while n <= #args do
  local flag = tostring(args[n]):match("^%-%-(%a+)$")
  if flag then opts[flag], n = args[n + 1], n + 2
  else plain[#plain + 1], n = args[n], n + 1 end
end
local BASE, WANT = plain[1] or REPO, plain[2] -- WANT: part on demand to include (get.lua)
-- someone is at the screen only when the installer is started by hand: not for the update button or scripts
local program = shell and fs.getName(shell.getRunningProgram())
local ask = #args == 0 and (program == "wget.lua" or program == "install.lua")

local fetched = {}
local function download(name)
  if fetched[name] then return fetched[name] end
  local r, err = http.get({url = BASE .. name, binary = true})
  if not r then error("Failed: " .. name .. " (" .. tostring(err) .. ")", 0) end
  fetched[name] = r.readAll()
  r.close()
  return fetched[name]
end
local function module(name) return assert(load(download(name), "@" .. name, "t", _ENV))() end

local function wrap(text, width)
  local lines, line = {}, nil
  for word in text:gmatch("%S+") do
    if line and #line + 1 + #word <= width then line = line .. " " .. word
    else
      lines[#lines + 1] = line
      line = word
    end
  end
  lines[#lines + 1] = line
  return lines
end

-- list to pick from with arrows, number or click; {label, details = {...}, off = unavailable}
local function choose(title, options, selected, foot)
  while true do
    local w, h = term.getSize()
    local lines = {} -- {text, option}
    for i, o in ipairs(options) do
      lines[#lines + 1] = {i .. "  " .. o[1], i, head = true}
      for _, detail in ipairs(o.details or {}) do
        for _, part in ipairs(wrap(detail, w - 4)) do lines[#lines + 1] = {"   " .. part, i} end
      end
    end
    local below = {}
    for _, text in ipairs(foot) do
      for _, part in ipairs(wrap(text, w)) do below[#below + 1] = part end
    end
    local room = h - 2 - #below
    local last = 1
    for i, line in ipairs(lines) do if line[2] == selected then last = i end end
    local first = math.max(1, last - room + 1)
    term.setBackgroundColor(colors.black)
    term.clear()
    local function put(y, text, fg, bg)
      term.setCursorPos(1, y)
      term.setTextColor(fg)
      term.setBackgroundColor(bg or colors.black)
      term.write(text:sub(1, w))
    end
    put(1, title, term.isColor() and colors.yellow or colors.white)
    for y = 1, math.min(room, #lines - first + 1) do
      local line = lines[first + y - 1]
      local o, on = options[line[2]], line.head and line[2] == selected
      local text = (on and "> " or "  ") .. line[1]
      put(y + 2, on and text .. (" "):rep(w - #text) or text,
        on and colors.black or (o.off or not line.head) and colors.lightGray or colors.white, on and colors.white)
    end
    for i, text in ipairs(below) do put(h - #below + i, text, colors.lightGray) end
    term.setBackgroundColor(colors.black)
    term.setTextColor(colors.white)

    local e = {os.pullEvent()}
    local picked
    if e[1] == "key" and (e[2] == keys.up or e[2] == keys.down) then
      local step = e[2] == keys.up and -1 or 1
      local i = selected + step
      while options[i] and options[i].off do i = i + step end
      if options[i] then selected = i end
    elseif e[1] == "key" and (e[2] == keys.enter or e[2] == keys.numPadEnter) then picked = selected
    elseif e[1] == "char" then picked = tonumber(e[2])
    elseif e[1] == "mouse_click" then
      local line = e[4] > 2 and e[4] <= room + 2 and lines[first + e[4] - 3]
      picked = line and line[2]
    end
    if options[picked] and not options[picked].off then
      term.clear()
      term.setCursorPos(1, 1)
      return picked
    end
  end
end

---------------------------------------------------------------- what is installed
-- disks in drives; the root of the computer is ""
local drives = {}
for _, side in ipairs(peripheral.getNames()) do
  local mount = peripheral.hasType(side, "drive") and disk.getMountPath(side)
  if mount then drives[#drives + 1] = {side = side, mount = mount, root = "/" .. mount} end
end
local computer = {root = ""}
local function installed(root) return fs.exists(root .. "/nexus/web.lua") end
local current = NEXUS_DIR and NEXUS_DIR:gsub("/nexus$", "")
if not current then
  current = installed("") and "" or nil
  for _, d in ipairs(drives) do
    if not current and installed(d.root) then current = d.root end
  end
end

---------------------------------------------------------------- language
local saved = settings.get("nexus.lang")
-- whoever had Nexus before it had languages was reading Portuguese; a new installation is in English
local lang = opts.lang or (saved == "pt" or saved == "en") and saved or current and "pt" or "en"
if ask then
  lang = LANGS[choose("Language / Idioma", {{"English"}, {"Portugu\234s"}}, lang == "pt" and 2 or 1, {})]
end
if lang ~= "en" and lang ~= "pt" then error("Unknown language: " .. tostring(lang), 0) end
local I, texts = module("nexus/i18n.lua"), module("nexus/lang/" .. lang .. ".lua")
local function t(key, values)
  local text = texts[key] or key
  return values and I.format(text, values) or text
end

local function ours(name)
  return (name == "nexus.lua" or name == "node.lua" or name == "doom.lua" or name == "zap.lua" or name:match("^nexus[%./][%w%._/%-]*$")) and not name:find("..", 1, true)
end
---------------------------------------------------------------- download
-- the list of files is src/files.txt; only paths inside Nexus are accepted
local FILES, listed = {}, {}
for name in download("files.txt"):gmatch("[^\r\n]+") do
  if not ours(name) then error(t("install.bad_path", {name = name}), 0) end
  listed[name] = true
  if name ~= VERSION then FILES[#FILES + 1] = name end
end
if not (listed[VERSION] and listed["nexus/get.lua"]) then error(t("install.incomplete_list"), 0) end
FILES[#FILES + 1] = VERSION -- last: an interrupted installation keeps offering the update

-- which parts on demand this installation already uses (or are asked for now)
local G = module("nexus/get.lua")
local used = {["lang_" .. lang] = true}
if WANT then used[WANT] = true end
for _, name in ipairs(FILES) do
  for key in pairs(G.parts(name)) do
    if current and name:find(G.PARTS[key].has) and fs.exists(current .. "/" .. name) then used[key] = true end
  end
end
local function keep(name)
  local parts = G.parts(name)
  for key in pairs(parts) do
    if used[key] then return true end
  end
  return next(parts) == nil
end

-- everything comes (up to 8 at once) before anything is written: a failure halfway keeps the installed
-- version. What does not stay on disk is downloaded too, to note which version it is
if ask then print("Nexus") end
print(t("install.downloading"))
print("")
print("")
local bar = select(2, term.getCursorPos()) - 2
local function progress(done, name)
  local width = term.getSize()
  local size = math.min(30, width - 10)
  local full = math.floor(size * done / #FILES)
  term.setCursorPos(1, bar)
  term.clearLine()
  term.write("[" .. ("#"):rep(full) .. ("-"):rep(size - full) .. "] " .. done .. "/" .. #FILES)
  term.setCursorPos(1, bar + 1)
  term.clearLine()
  term.write(name:sub(1, width))
  term.setCursorPos(1, bar + 2)
end
local got, hashes, nxt, done = {}, {}, 0, 0
local function worker()
  while nxt < #FILES do
    nxt = nxt + 1
    local i = nxt
    local body = download(FILES[i])
    done = done + 1
    progress(done, FILES[i])
    if next(G.parts(FILES[i])) then hashes[FILES[i]] = G.hash(body) end
    if keep(FILES[i]) then got[i] = FILES[i]:find("%.lua$") and G.slim(body) or body end
  end
end
local workers = {}
for i = 1, 8 do workers[i] = worker end
parallel.waitForAll(table.unpack(workers))

local manifest = {"base " .. BASE}
for _, name in ipairs(FILES) do manifest[#manifest + 1] = hashes[name] and name .. " " .. hashes[name] or name end
manifest = table.concat(manifest, "\n") .. "\n"
local size = #manifest
for i in ipairs(FILES) do size = size + (got[i] and #got[i] or 0) end
local need = size + 10000
local dropped = {} -- parts nobody uses that leave a full disk

---------------------------------------------------------------- where
local function present(path) return fs.exists(path) and fs.getSize(path) or 0 end
local function kb(bytes) return math.ceil(bytes / 1000) end -- the game counts a floppy as 125 KB = 125000 bytes
-- what a place holds: files Nexus installed there before and left the project, room, why it cannot take it
local function inspect(place)
  local root = place.root
  local path, old = root == "" and "/" or root, 0
  place.gone = {}
  local f = fs.open(root .. "/nexus/manifest", "r")
  if f then
    for name in f.readAll():gmatch("([^\n ]+)[^\n]*") do
      if ours(name) and not listed[name] and fs.exists(root .. "/" .. name) then place.gone[#place.gone + 1] = name end
    end
    f.close()
  end
  for i, name in ipairs(FILES) do
    if got[i] then old = old + present(root .. "/" .. name)
    elseif dropped[name] and fs.exists(root .. "/" .. name) then place.gone[#place.gone + 1] = name end
  end
  for _, name in ipairs(place.gone) do old = old + present(root .. "/" .. name) end
  place.free, place.old = fs.getFreeSpace(path), old + present(root .. "/nexus/manifest")
  local capacity = fs.getCapacity(path)
  place.why, place.small = nil, nil
  if fs.isReadOnly(path) then place.why = t("install.read_only")
  elseif capacity and capacity < need then place.why, place.small = t("install.too_small", {size = kb(capacity)}), true
  elseif place.free + place.old < need then place.why = t("install.no_space") end
end
inspect(computer)
for _, d in ipairs(drives) do inspect(d) end
-- an update that does not fit where Nexus already is: unused parts leave, the least recently used first
-- (get.lua); they are still published, so they come back when asked for
local freed = {}
local here = not opts.to and not (ask and #drives > 0) and current
for _, place in ipairs{computer, table.unpack(drives)} do
  if place.root == here and place.why and fs.exists(here .. "/nexus/manifest") then
    local keep = {["lang_" .. lang] = true}
    if WANT then keep[WANT] = true end
    for _, group in ipairs(G.removable(here, FILES, keep)) do
      if not place.why then break end
      for _, name in ipairs(group.files) do dropped[name] = true end
      size = #manifest
      for i, name in ipairs(FILES) do
        if dropped[name] then got[i] = nil end
        size = size + (got[i] and #got[i] or 0)
      end
      need = size + 10000
      freed[#freed + 1] = t(G.PARTS[group.part].name)
      inspect(place)
    end
  end
end
local function label(place) return place.side and t("install.disk", {name = place.side}) or t("install.this_computer") end

local places, target = {computer}, nil
for _, d in ipairs(drives) do places[#places + 1] = d end
local at = 1
for i, p in ipairs(places) do if p.root == current then at = i end end

if opts.to then
  for _, p in ipairs(places) do
    local named = opts.to == "computer" and p == computer or opts.to == "disk" and p ~= computer
      or p ~= computer and p.mount == fs.combine(opts.to, "")
    if not target and named and not p.why then target = p end
  end
  if not target then error(t("install.no_target", {to = opts.to}), 0) end
elseif ask and #drives > 0 then
  local options, foot, any, small = {}, {t("install.keys")}, false, false
  for i, p in ipairs(places) do
    local free = t("install.free", {free = math.floor((p.free + p.old) / 1000), need = kb(need)})
    options[i] = {label(p), details = {free, p.why}, off = p.why ~= nil}
    any, small = any or not p.why, small or p.small
  end
  if small then table.insert(foot, 1, t("install.floppy_note")) end
  if any then
    while options[at].off do at = at % #options + 1 end
    target = places[choose(t("install.where"), options, at, foot)]
  end
elseif current and current ~= "" then
  for _, p in ipairs(drives) do if p.root == current then target = p end end
  if not target then error(t("install.insert_disk"), 0) end
end
target = target or computer
if target.why then error(t("install.need_space", {kb = kb(need - target.old)}), 0) end

---------------------------------------------------------------- write
local root = target.root
local fresh, written = not installed(root), {}
local function write(path, data)
  local file = fs.open(path, "wb")
  if not (file and pcall(file.write, data) and pcall(file.close)) then
    if fresh then
      for _, each in ipairs(written) do fs.delete(each) end
    end
    error(t("install.write_failed", {path = path}), 0)
  end
  written[#written + 1] = path
end
print(t("install.installing", {where = label(target), size = kb(size)}))
if freed[1] then
  local bytes = 0
  for name in pairs(dropped) do bytes = bytes + present(root .. "/" .. name) end
  print(t("get.freed", {kb = math.floor(bytes / 1024), parts = table.concat(freed, ", ")}))
end
for _, name in ipairs(target.gone) do fs.delete(root .. "/" .. name) end
for i, name in ipairs(FILES) do
  if got[i] then
    if name == VERSION then write(root .. "/nexus/manifest", manifest) end
    write(root .. "/" .. name, got[i])
  end
end

-- on a disk: the computer keeps only one launcher per program; its own copy of Nexus goes
if root ~= "" then
  if installed("") then
    for _, name in ipairs(FILES) do
      if name:find("^nexus/") then fs.delete("/" .. name) end
    end
    for _, name in ipairs(computer.gone) do fs.delete("/" .. name) end
    fs.delete("/nexus/manifest")
  end
  local stub = ([[-- Nexus is on a disk: runs the program of the same name there (written by install.lua)
for _, side in ipairs(peripheral.getNames()) do
  local mount = peripheral.hasType(side, "drive") and disk.getMountPath(side)
  if mount and fs.exists(fs.combine(mount, "nexus/web.lua")) then
    shell.execute("/" .. fs.combine(mount, fs.getName(shell.getRunningProgram())), ...)
    return
  end
end
printError(%q)
]]):format(t("install.insert_disk"))
  fresh = false
  for _, name in ipairs(FILES) do
    if not name:find("/") then write("/" .. name, stub) end
  end
end

settings.set("nexus.lang", lang)
settings.set("nexus.updated", os.epoch("utc")) -- which devices are behind (nexus/fleet.lua)
pcall(settings.save) -- full disk: the choice holds until the computer restarts
print(t("install.done"))
if root ~= "" then print(t("install.keep_disk")) end
