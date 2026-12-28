-- the installer with someone at the screen (language, computer or disk) and without, on a fake
-- computer with drives; then what it installed: the launchers on the computer and the copy on the disk
_ENV = _ENV or _G
table.unpack = table.unpack or unpack
local out, native = print, loadfile
local function real(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
local INSTALLER = real("install.lua")

local files, drives, room, prefs, screen, events, running, errors
local COMPUTER = {capacity = 1000000}
local function norm(p) return (p:gsub("^/+", ""):gsub("/+$", "")) end
local function volume(path)
  local first = norm(path):match("^[^/]+")
  for _, d in pairs(drives) do if d.mount == first then return d, first end end
  return COMPUTER, ""
end
local function used(mount)
  local n = 0
  for path, body in pairs(files) do if select(2, volume(path)) == mount then n = n + #body end end
  return n
end
fs = {
  exists = function(p) p = norm(p) if p == "" or files[p] then return true end
    for _, d in pairs(drives) do if d.mount == p then return true end end
    return false end,
  getSize = function(p) return #files[norm(p)] end,
  getFreeSpace = function(p) local d, mount = volume(p) return d.free or d.capacity - used(mount) end,
  getCapacity = function(p) return volume(p).capacity end,
  isReadOnly = function(p) return volume(p).readonly == true end,
  delete = function(p) files[norm(p)] = nil end,
  move = function(a, b) a, b = norm(a), norm(b) assert(files[a] and not files[b]) files[a], files[b] = nil, files[a] end,
  combine = function(a, b) return norm(a == "" and b or a .. "/" .. b) end,
  getDir = function(p) return norm(p):match("^(.*)/") or "" end,
  getName = function(p) return norm(p):match("[^/]*$") end,
  open = function(p, mode)
    p = norm(p)
    if mode:sub(1, 1) == "r" then
      if not files[p] then return nil, p .. ": No such file" end
      return {readAll = function() return files[p] end, close = function() end}
    end
    return {write = function(s)
      local d, mount = volume(p)
      if room == mount or used(mount) - #(files[p] or "") + #s > d.capacity then error("Out of space", 0) end
      files[p] = s
    end, close = function() end}
  end,
}
peripheral = {
  getNames = function() local r = {} for k in pairs(drives) do r[#r + 1] = k end table.sort(r) return r end,
  hasType = function(name, kind) return kind == "drive" and drives[name] ~= nil end,
}
disk = {getMountPath = function(name) return drives[name] and drives[name].mount end}
settings = {get = function(k, d) if prefs[k] == nil then return d end return prefs[k] end,
  set = function(k, v) prefs[k] = v end, save = function() return true end}
shell = {getRunningProgram = function() return running end}
sleep = function() end
os.epoch = function() return 5000 end
http = {get = function(o)
  local url = type(o) == "table" and o.url or o
  local n = url:match("^base/(.*)") or url:match("/src/(.*)")
  local body = n and real("src/" .. n) or INSTALLER
  return {readAll = function() return body end, close = function() end}
end}
parallel = {waitForAll = function(...) for _, f in ipairs{...} do f() end end}

-- a terminal with a cursor; colors are refused like on a computer without color
local W, H, cx, cy, color = 51, 19, 1, 1, false
colors = {white = 1, black = 32768, yellow = 16, gray = 128, lightGray = 256, lime = 32}
keys = {up = "up", down = "down", enter = "enter", numPadEnter = "numPadEnter"}
local function paint(c) assert(color or c == 1 or c == 32768 or c == 128 or c == 256, "failed: color " .. c .. " on a computer without color") end
local function line(y) return screen[y] or (" "):rep(W) end
term = {
  getSize = function() return W, H end, getCursorPos = function() return cx, cy end,
  setCursorPos = function(x, y) cx, cy = x, y end, isColor = function() return color end,
  setTextColor = paint, setBackgroundColor = paint,
  clear = function() screen = {} end, clearLine = function() screen[cy] = nil end,
  write = function(s)
    assert(cy >= 1 and cy <= H, "failed: wrote off the screen: " .. s)
    assert(cx + #s - 1 <= W, "failed: wider than " .. W .. ": " .. s)
    screen[cy] = (line(cy):sub(1, cx - 1) .. s .. line(cy):sub(cx + #s)):sub(1, W)
    cx = cx + #s
  end,
}
local function scroll() for y = 1, H do screen[y] = screen[y + 1] end screen[H + 1] = nil end
print = function(s)
  s = tostring(s or "")
  repeat
    screen[cy], s = (s:sub(1, W) .. (" "):rep(W)):sub(1, W), s:sub(W + 1)
    cx, cy = 1, cy + 1
    if cy > H then scroll() cy = H end -- as in the game: the cursor never leaves the screen
  until s == ""
end
printError = function(s) errors[#errors + 1] = s print(s) end
local function text() local r = {} for y = 1, H do r[y] = (line(y):gsub(" +$", "")) end return table.concat(r, "\n") end
local function find(w) for y = 1, H do local x = line(y):find(w, 1, true) if x then return x, y end end end
local function see(w) assert(find(w), "failed: no '" .. w .. "' on screen:\n" .. text()) end
-- events: each step looks at the screen and answers with one event
os.pullEvent = function()
  local step = table.remove(events, 1)
  assert(step, "failed: asked for input that no one gives:\n" .. text())
  return table.unpack(step())
end
local function key(k) return function() return {"key", k} end end
local function char(c) return function() return {"char", c} end end
local function click(w) return function() local x, y = find(w) assert(x, "failed: no " .. w .. "\n" .. text()) return {"mouse_click", 1, x, y} end end
local function look(f, event) return function() f() return event() end end

-- run by hand (wget run): no arguments, someone answers
local function reset()
  files, drives, room, prefs, screen, events, errors = {}, {}, nil, {}, {}, {}, {}
  running, cx, cy, W, H, color, NEXUS_DIR = "rom/programs/http/wget.lua", 1, 1, 51, 19, false, nil
  COMPUTER.free = nil
end
local function install(...)
  screen, cx, cy = {}, 1, 1
  local f = assert(load(INSTALLER, "@install.lua", "t", _ENV))
  local ok, e = pcall(f, ...)
  return ok, tostring(e)
end
local function count(prefix) local n = 0 for k in pairs(files) do if k:sub(1, #prefix) == prefix then n = n + 1 end end return n end
local LAUNCHERS = {"doom.lua", "nexus.lua", "node.lua", "zap.lua"}

---------------------------------------------------------------- language
reset()
events = {look(function() see("Language / Idioma") see("1  English") see("2  Portugu\234s") end, char("2"))}
assert(install())
assert(prefs["nexus.lang"] == "pt", "failed: language not saved")
assert(files["nexus/lang/pt.lua"] and files["nexus/lang/en.lua"], "failed: the chosen language and the reserve")
see("Pronto! Digite: nexus")
assert(not find("Onde instalar"), "failed: no drive, no question:\n" .. text())
-- again: the saved language is selected, and Enter keeps it
events = {key("enter")}
assert(install())
assert(prefs["nexus.lang"] == "pt")
-- arrows, numeric pad Enter and click
events = {key("up"), key("numPadEnter")}
assert(install())
assert(prefs["nexus.lang"] == "en" and files["nexus/lang/en.lua"] and files["nexus/lang/pt.lua"], "failed: arrows")
see("Done! Type: nexus")
events = {key("down"), key("up"), key("down"), key("enter")}
assert(install())
assert(prefs["nexus.lang"] == "pt", "failed: down")
events = {click("English")}
assert(install())
assert(prefs["nexus.lang"] == "en", "failed: click")
-- Ctrl+T at the question: nothing written
reset()
events = {function() error("Terminated", 0) end}
assert(not install() and next(files) == nil, "failed: wrote after Ctrl+T")

---------------------------------------------------------------- an installation from before the languages
reset()
running, files["nexus/web.lua"] = "nexus.lua", "old"
assert(install()) -- the update button: who had Nexus read Portuguese and goes on reading it
assert(prefs["nexus.lang"] == "pt" and files["nexus/lang/pt.lua"] and files["nexus/lang/en.lua"], "failed: the old installation changed language")
reset()
files["nexus/web.lua"], events = "old", {key("enter")}
assert(install() and prefs["nexus.lang"] == "pt", "failed: the old installation is not offered Portuguese first")
reset()
running = "startup.lua"
assert(install("base/") and prefs["nexus.lang"] == "en" and not files["nexus/lang/pt.lua"], "failed: a new installation is English")

---------------------------------------------------------------- where
reset()
events = {char("1")}
assert(install())
local onComputer = count("nexus/")
assert(onComputer > 20)
files["nexus/meu.lua"], files["startup.lua"] = "mine", "mine"
files["nexus/old.lua"], files["nexus/manifest"] = "once ours", files["nexus/manifest"] .. "nexus/old.lua\n"
drives = {left = {mount = "disk", capacity = 125000}, right = {mount = "disk2", capacity = 1000000},
  back = {mount = "disk3", capacity = 1000000, readonly = true}}
events = {char("1"), look(function()
  see("Where to install?")
  see("This computer") see("Disk (right)") see("Disk (left)") see("Disk (back)")
  see("No: holds only 125 KB") see("No: read-only") see("KB free, needs ")
  see("A standard floppy (125 KB) is too small")
  out("--- 51x19 ---\n" .. text())
end, char("2")), -- an unavailable line does nothing
  click("Disk (right)")}
assert(install())
see("Keep the disk in the drive.")
assert(files["disk2/nexus/web.lua"] and files["disk2/nexus/manifest"] and files["disk2/nexus.lua"], "failed: not on the disk")
assert(not files["nexus/old.lua"], "failed: left a file Nexus no longer has")
assert(files["disk2/nexus/lang/en.lua"] and count("disk/") == 0 and count("disk3/") == 0)
assert(count("nexus/") == 1 and files["nexus/meu.lua"] == "mine" and files["startup.lua"] == "mine", "failed: copy left on the computer: " .. count("nexus/"))
for _, name in ipairs(LAUNCHERS) do
  assert(files[name] and #files[name] < 800 and files[name]:find("shell.execute", 1, true), "failed: no launcher " .. name)
end

---------------------------------------------------------------- the launchers
local ran
local function launch(program, ...)
  running, ran, errors = program, nil, {}
  local env = setmetatable({shell = {getRunningProgram = function() return running end,
    execute = function(path, ...) ran = {path, ...} return true end}}, {__index = _G})
  env._ENV = env
  local chunk = assert(load(files[program], "@" .. program, "t", env))
  if setfenv then setfenv(chunk, env) end
  chunk(...)
end
launch("nexus.lua", "a b", "c")
assert(ran and ran[1] == "/disk2/nexus.lua" and ran[2] == "a b" and ran[3] == "c", "failed: stub")
drives.right.mount, drives.left.mount = "disk", "disk2" -- the disk changed place
local moved = {}
for path, body in pairs(files) do moved[path:gsub("^disk2/", "disk/")] = body end
files = moved
launch("node.lua")
assert(ran and ran[1] == "/disk/node.lua", "failed: stub after the mount changed")
local kept = drives.right
drives.right = nil
launch("zap.lua")
assert(not ran and errors[1] == "Nexus is on a disk: insert it and run again", "failed: no disk: " .. tostring(errors[1]))
drives.right = kept
-- the launcher that is on the disk finds its own files
local asked = {}
local function open(program, path)
  local env = setmetatable({shell = {getRunningProgram = function() return path end}, fs = fs,
    loadfile = function(p) asked[#asked + 1] = p return function() return {t = tostring, release = function() end} end end}, {__index = _G})
  env._ENV = env
  local chunk = assert(load(files[program], "@" .. path, "t", env))
  if setfenv then setfenv(chunk, env) end
  chunk()
  return env.NEXUS_DIR
end
assert(open("disk/nexus.lua", "disk/nexus.lua") == "/disk/nexus" and asked[1] == "/disk/nexus/i18n.lua" and asked[2] == "/disk/nexus/web.lua", "failed: " .. tostring(asked[1]))

---------------------------------------------------------------- nobody at the screen
-- the update button: the launcher on the disk runs the installer with no arguments
running, NEXUS_DIR, events = "disk/nexus.lua", "/disk/nexus", {}
files["disk/nexus/web.lua"] = "old"
assert(install())
assert(files["disk/nexus/web.lua"] ~= "old" and count("nexus/") == 1, "failed: update from the disk")
-- the same from an older launcher, which sets no NEXUS_DIR, and from get.lua (URL and part)
NEXUS_DIR, files["disk/nexus/web.lua"] = nil, "old"
running = "nexus.lua"
assert(install())
assert(files["disk/nexus/web.lua"] ~= "old", "failed: found the copy on the disk")
NEXUS_DIR = "/disk/nexus"
assert(install("base/", "files"))
assert(files["disk/nexus/files.lua"] and not files["nexus/files.lua"], "failed: part on the disk")
-- a part asked for later goes to the disk too
loadfile = function(p, _, env) return load(assert(files[norm(p)], "failed: not installed: " .. p), "@" .. p, "t", env) end
files["disk/nexus/tv.lua"] = nil
local G = assert(load(real("src/nexus/get.lua"), "@get.lua", "t", _ENV))()
assert(G.MANIFEST == "/disk/nexus/manifest", G.MANIFEST)
assert(G.need("video", function() end) == true and files["disk/nexus/tv.lua"] and not files["nexus/tv.lua"], "failed: on demand")
loadfile = native
-- arguments
reset()
running = "startup.lua"
assert(install("base/", "--lang", "pt"))
assert(prefs["nexus.lang"] == "pt" and files["nexus/web.lua"])
reset()
drives = {right = {mount = "disk", capacity = 1000000}}
assert(install("--lang", "en", "--to", "disk"))
assert(files["disk/nexus/web.lua"] and not files["nexus/web.lua"], "failed: --to disk")
assert(install("--to", "computer"))
assert(files["nexus/web.lua"] and not files["nexus.lua"]:find("shell.execute", 1, true), "failed: back to the computer")
for _, bad in ipairs{{"--to", "disk"}, {"--to", "disk9"}} do
  reset()
  drives = {right = {mount = "disk", capacity = 125000}}
  local ok, e = install("base/", table.unpack(bad))
  assert(not ok and e:find("Cannot install on", 1, true) and next(files) == nil, "failed: " .. e)
end
reset()
local ok, e = install("base/", "--lang", "de")
assert(not ok and e:find("de", 1, true) and next(files) == nil, "failed: unknown language: " .. e)
reset() -- a setting someone typed wrong is not a reason to stop an update
prefs["nexus.lang"], running = "de", "startup.lua"
assert(install("base/") and files["nexus/lang/en.lua"], "failed: saved unknown language")

---------------------------------------------------------------- it does not fit
reset()
assert(install("base/", "--lang", "en"))
local before = {}
for k, v in pairs(files) do before[k] = v end
local function intact(why)
  for k, v in pairs(before) do assert(files[k] == v, "failed: " .. why .. " touched " .. k) end
  for k in pairs(files) do assert(before[k], "failed: " .. why .. " left " .. k) end
end
drives, room = {right = {mount = "disk", capacity = 1000000}}, "disk" -- the disk refuses every write
ok, e = install("base/", "--to", "disk")
assert(not ok and e:find("disk full", 1, true), "failed: " .. e)
intact("disk full")
room, drives.right.free = nil, 1000
ok, e = install("base/", "--to", "disk")
assert(not ok and e:find("Cannot install on", 1, true), "failed: " .. e)
intact("no space")
reset()
COMPUTER.free = 5000
events = {char("1")}
ok, e = install()
assert(not ok and e:find("Not enough space", 1, true) and next(files) == nil, "failed: " .. e)

---------------------------------------------------------------- every screen size
for _, size in ipairs{{51, 19}, {39, 13}, {26, 20}} do
  for _, c in ipairs{false, true} do
    for _, lang in ipairs{"1", "2"} do
      reset()
      W, H, color = size[1], size[2], c
      drives = {left = {mount = "disk", capacity = 125000}, right = {mount = "disk2", capacity = 1000000},
        back = {mount = "disk3", capacity = 1000000}}
      -- walks to the last line, so every choice is shown at least once
      local shown = {}
      local function note() for _, w in ipairs{"(back)", "(left)", "(right)"} do if find(w) then shown[w] = true end end end
      events = {char(lang), look(note, key("down")), look(note, key("down")), look(note, key("down")), look(note, key("enter"))}
      assert(install())
      assert(shown["(back)"] and shown["(left)"] and shown["(right)"], "failed: a choice never shown at " .. W .. "x" .. H)
      assert(files["disk2/nexus/web.lua"], "failed: the last choice at " .. W .. "x" .. H) -- back, left (no), right
    end
  end
end
-- the update a central asks for (nexus/fleet.lua) runs this installer beside another program: nothing on its screen
reset()
assert(install("base/", nil, "--lang", "pt"))
files["nexus/web.lua"], NEXUS_DIR, running, screen, prefs["nexus.updated"] = "old", "/nexus", "startup/install.lua", {"PROGRAM"}, nil
loadfile = function(path) return native((path:gsub("^/nexus", "src/nexus"))) end
local F = assert(loadfile("/nexus/fleet.lua"))(nil, function(k) return k end)
local updated, why = F.update()
loadfile = native
assert(updated, "failed: " .. tostring(why))
assert(files["nexus/web.lua"] ~= "old" and prefs["nexus.updated"] == 5000, "failed: not updated")
assert(screen[1] == "PROGRAM" and not screen[2], "failed: drew over the program:\n" .. text())
-- the installation may be on a disk: a "/nexus/..." path in the code would miss it
for name in real("src/files.txt"):gmatch("[^\n]+") do
  if name:find("%.lua$") then
    for l in real("src/" .. name):gmatch("[^\n]+") do
      assert(l:find("^%s*%-%-") or not l:find('"/nexus/', 1, true), "failed: fixed path in " .. name .. ": " .. l)
    end
  end
end
out("INSTALLCLI OK")
