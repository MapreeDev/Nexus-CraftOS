-- the installer writes exactly what is in src/ and breaks nothing if something fails
local function real(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
local disk, order, fail, list, flying, peak, FREE, die, offline, fail404
local changed, full = {}, nil -- published versions that differ; a write that fails when the disk is full
table.unpack = table.unpack or unpack -- CraftOS has table.unpack
sleep = function() end
os.epoch = function() return 0 end
http = {get = function(o)
  local n = o.url:match("^base/(.*)") or o.url
  flying = flying + 1
  peak = math.max(peak, flying)
  if coroutine.running() then coroutine.yield() end -- as in the game: other tasks run
  flying = flying - 1
  if n == fail then return nil, "404", fail404 end
  if offline then return nil, "Could not connect" end
  local body = n == "files.txt" and list or changed[n] or (n:find("install.lua$") and real("install.lua")) or real("src/" .. n)
  return {readAll = function() return body end, close = function() end}
end}
parallel = {waitForAll = function(...)
  local cs = {}
  for i, f in ipairs{...} do cs[i] = coroutine.create(f) end
  local alive = true
  while alive do
    alive = false
    for _, c in ipairs(cs) do
      if coroutine.status(c) ~= "dead" then
        local ok, e = coroutine.resume(c)
        if not ok then error(e, 0) end
        alive = true
      end
    end
  end
end}
fs = {getCapacity = function() return 1000000 end, isReadOnly = function() return false end,
  exists = function(p) return disk[p] ~= nil end, getSize = function(p) return #disk[p] end, getFreeSpace = function() return FREE end,
  delete = function(p) disk[p] = nil end,
  move = function(a, b) assert(disk[a] and not disk[b], "move " .. a .. " " .. b) disk[a], disk[b] = nil, disk[a] end,
  open = function(p, mode)
    if p == die then error("disco", 0) end
    if mode:sub(1, 1) == "r" then
      if not disk[p] then return nil, p .. ": No such file" end
      return {readAll = function() return disk[p] end, close = function() end}
    end
    return {write = function(s)
      if full and p:find(full, 1, true) then error("Out of space", 0) end
      disk[p] = s order[#order + 1] = p end, close = function() end}
  end}
-- nobody at the screen, no drives
settings = {get = function(_, d) return d end, set = function() end, save = function() end}
peripheral = {getNames = function() return {} end}
term = {getSize = function() return 51, 19 end, getCursorPos = function() return 1, 3 end,
  setCursorPos = function() end, clearLine = function() end, write = function() end}
local out = print
print = function() end

-- files.txt is the exact list of what exists in src/
local all, n = {}, 0
for name in io.popen("cd src && find . -type f ! -name files.txt | sed 's|^\\./||' | LC_ALL=C sort"):lines() do all[#all + 1] = name end
local published = real("src/files.txt")
assert(published == table.concat(all, "\n") .. "\n",
  "src/files.txt is out of date: cd src && find . -type f ! -name files.txt | sed 's|^\\./||' | LC_ALL=C sort > files.txt")

local function run()
  disk, order, flying, peak = {}, {}, 0, 0
  return pcall(assert(loadfile("install.lua")), "base/")
end
local function refused(why)
  local ok, e = run()
  assert(not ok and next(disk) == nil, why)
  return tostring(e)
end
list, FREE = published, 1e6
fail = "nexus/engine/svg.lua"
assert(refused("falha no meio gravou arquivos"):find("svg.lua", 1, true), "error without the file name")
fail = "files.txt"
refused("wrote without files.txt")
fail = nil
FREE = 1000
refused("wrote without space")
FREE = 1e6
for _, bad in ipairs{"nexus/../startup.lua", "startup.lua", "/nexus/web.lua", "nexusx.lua", "nexus/a b.lua",
  "nexus/a:b.lua", "zapx.lua", "nexus\\..\\x", "rom/nexus/x.lua"} do
  list = published .. bad .. "\n"
  assert(refused("accepted " .. bad):find("files.txt", 1, true), "error without explanation: " .. bad)
end
for _, bad in ipairs{"", "nexus.lua\n", "<html>404</html>"} do
  list = bad
  refused("accepted list '" .. bad .. "'")
end

list = published
assert(run())
local G = assert(loadfile("src/nexus/get.lua"))()
local function optional(name) return next(G.parts(name)) ~= nil end
for _, name in ipairs{"nexus/gpu.lua", "nexus/webgpu.lua", "nexus/screen.lua", "nexus/js/init.lua", "nexus/js/intl.lua", "nexus/js/dom.lua", "nexus/node/init.lua", "nexus/node/util.js", "nexus/tunnel.lua", "nexus/doom.lua", "nexus/engine/webp.lua", "nexus/engine/webpl.lua", "nexus/files.lua", "nexus/auth.lua", "nexus/tv.lua", "nexus/zap/server.js", "nexus/zap/client.js", "nexus/zap/client.html", "nexus/lang/pt.lua"} do
  assert(optional(name), "falhou: deveria ser sob demanda: " .. name)
end
for _, name in ipairs{"nexus.lua", "node.lua", "doom.lua", "zap.lua", "nexus/web.lua", "nexus/engine/init.lua", "nexus/get.lua", "nexus/net.lua", "nexus/i18n.lua", "nexus/lang/en.lua"} do
  assert(not optional(name), "falhou: faz parte do nucleo: " .. name)
end
-- slimming does not change the program or the error lines
local function same(a, b, name)
  assert(string.dump(assert(load(a, "=x"))) == string.dump(assert(load(b, "=x"))), "falhou: enxugar mudou " .. name)
end
local before, after = 0, 0
for _, name in ipairs(all) do
  local want = real("src/" .. name)
  if name:find("%.lua$") then same(G.slim(want), want, name) end
  local got = disk["/" .. name]
  if optional(name) then assert(not got, "falhou: instalou o que e sob demanda: " .. name)
  else
    n = n + 1
    assert(got == (name:find("%.lua$") and G.slim(want) or want), "falhou: faltou ou mudou " .. name)
    after = after + #got
  end
  before = before + #want
end
for _, tricky in ipairs{'local a = 1 .. "x" -- fim\nreturn a - -1, a .. .5, {[ [[k]] ] = 2}', 'local t = {[ [=[a]=] ]=3}\nreturn t, 3 .. .5',
  'return "a\\\n -- nao e comentario", \'--[[ nem\', [[\n  -- texto\n]], --[==[ some\n\n ]==] 1', 'local x\nx = 0x1F\nreturn x and not x or x',
  'return "\\z\n   fim", "\\\\" -- \\'} do
  same(G.slim(tricky), tricky, tricky)
end
assert(after + #disk["/nexus/manifest"] < 650000, "falhou: nucleo grande demais: " .. after)
assert(#order == n + 1 and not disk["/files.txt"], "wrote extra")
assert(order[#order] == "/nexus/version.lua", "version.lua was not the last")
assert(peak > 1 and peak <= 8, "parallel downloads: " .. peak)

-- update: keeps what is already here (a complete old install loses nothing), deletes only what was from
-- Nexus that left the project, and never a player's file
local function install(want)
  order = {}
  return assert(loadfile("install.lua"))("base/", want)
end
disk["/nexus/node/init.lua"] = "velho"
disk["/nexus/engine/webp.lua"] = "velho"
disk["/nexus/velho.lua"] = "era do Nexus"
disk["/nexus/config.json"] = "services of the player"
disk["/nexus/meu.lua"], disk["/startup.lua"] = "do jogador", "do jogador"
disk["/nexus/manifest"] = disk["/nexus/manifest"] .. "nexus/velho.lua\n../startup.lua\nstartup.lua\n"
install()
assert(disk["/nexus/config.json"] == "services of the player", "failed: the update lost config.json")
assert(not disk["/nexus/velho.lua"], "falhou: nao apagou o que saiu do projeto")
assert(disk["/nexus/meu.lua"] == "do jogador" and disk["/startup.lua"] == "do jogador", "falhou: apagou arquivo do jogador")
for _, name in ipairs{"nexus/node/init.lua", "nexus/node/util.js", "nexus/tunnel.lua", "nexus/engine/webp.lua", "nexus/engine/webpl.lua"} do
  assert(disk["/" .. name] and disk["/" .. name] ~= "velho", "falhou: atualizacao perdeu " .. name)
end
assert(not disk["/nexus/doom.lua"], "falhou: instalou o Doom sem ninguem usar")

-- install interrupted while writing: the old version stays, and the button comes back
disk = {} install() disk["/nexus/version.lua"] = nil
die = order[math.floor(#order / 2)]
assert(not run() and not disk["/nexus/version.lua"], "version.lua written too early")
die = nil
full = "nexus/web.lua"
local ok, why = run()
assert(not ok and tostring(why):find("disk full") and not disk["/nexus/version.lua"], "falhou: disco cheio sem motivo: " .. tostring(why))
full = nil

---------------------------------------------------------------- on demand
local host = loadfile -- the installed files are read from src/
loadfile = function(p, ...) return host((p:gsub("^/nexus", "src/nexus")), ...) end
local function get() return assert(host("src/nexus/get.lua"))() end
local function fresh() disk, order, offline, full, fail, fail404, changed, FREE = {}, {}, false, nil, nil, nil, {}, 1e6 install() order = {} end
local function node_files() local c = 0 for k in pairs(disk) do if k:find("^/nexus/node/") or k:find("^/nexus/js/") or k == "/nexus/tunnel.lua" or k == "/nexus/auth.lua" then c = c + 1 end end return c end
local said = {}
local function say(s) said[#said + 1] = s end
fresh()
offline = true
local ok, why = get().need("node", say)
assert(not ok and why:find("No network to download Node", 1, true) and node_files() == 0, "falhou: sem rede: " .. tostring(why))
assert(said[1] and said[1]:find("Node"), "falhou: nao avisou que ia baixar")
offline, FREE = false, 5000
ok, why = get().need("node", say)
assert(not ok and why:find("Not enough space for Node", 1, true) and why:find("KB") and node_files() == 0, "falhou: sem espaco: " .. tostring(why))
FREE, full = 1e6, "nexus/node/ws.js"
ok, why = get().need("node", say)
assert(not ok and why:find("space") and node_files() == 0, "falhou: disco cheio no meio deixou pedacos: " .. tostring(why) .. node_files())
for k in pairs(disk) do assert(not k:find("%.new$"), "falhou: sobrou " .. k) end
full = nil
assert(get().need("node", say) == true and node_files() == 30, "falhou: Node sob demanda: " .. node_files())
assert(disk["/nexus/node/init.lua"] == get().slim(real("src/nexus/node/init.lua")), "falhou: veio sem enxugar")
said, order = {}, {}
assert(get().need("node", say) == true and #order == 0 and #said == 0, "falhou: baixou de novo")
assert(get().need("webp", say) == true and disk["/nexus/engine/webpl.lua"], "falhou: WebP sob demanda")
-- the published version changed: updates everything together, never mixes
for _, how in ipairs{"conteudo", "404"} do
  fresh()
  local web = real("src/nexus/web.lua") .. "\n-- novo\nlocal NOVO = 1"
  changed["nexus/web.lua"] = web
  if how == "404" then
    fail, fail404 = "nexus/doom.lua", {}
    list = published:gsub("nexus/doom%.lua\n", "nexus/doom2.lua\n")
    changed["nexus/doom2.lua"] = "return 2"
  else changed["nexus/doom.lua"] = "return 1" end
  local r, e = get().need("doom", say)
  assert(r == "updated", "falhou: " .. how .. ": " .. tostring(r) .. " " .. tostring(e))
  assert(disk["/nexus/web.lua"] == get().slim(web), "falhou: misturou versoes")
  if how == "conteudo" then assert(disk["/nexus/doom.lua"] == "return 1" and disk["/nexus/tunnel.lua"], "falhou: sem o que pediu") end
  list = published
end
-- an update on a full disk: parts nobody uses leave and do not come back; the ones in use stay
local function occupied() local c = 0 for _, v in pairs(disk) do c = c + #v end return c end
local free_ = fs.getFreeSpace
for _, how in ipairs{"button", "need"} do
  fresh()
  for _, key in ipairs{"node", "webp", "video"} do assert(get().need(key, say) == true) end
  _G.__nexus_parts = nil -- restarted since
  disk["/nexus/config.json"] = '{"services":{}}'
  disk["/nexus/meu.lua"] = "do jogador"
  changed["nexus/web.lua"] = real("src/nexus/web.lua") .. "\n-- novo\nlocal NOVO = '" .. ("n"):rep(20000) .. "'"
  local capacity = occupied() + 10500
  fs.getFreeSpace = function() return capacity - occupied() end
  local printed = {}
  print = function(s) printed[#printed + 1] = s end
  if how == "button" then
    install()
  else
    changed["nexus/doom.lua"] = "return 1"
    local r, e = get().need("doom", say)
    assert(r == "updated" and disk["/nexus/doom.lua"], "failed: full disk update: " .. tostring(r) .. " " .. tostring(e))
  end
  print = function() end
  assert(disk["/nexus/web.lua"] == get().slim(changed["nexus/web.lua"]), "failed: " .. how .. ": not updated")
  assert(disk["/nexus/node/init.lua"] and disk["/nexus/js/init.lua"], "failed: lost the service's parts")
  assert(not disk["/nexus/engine/webp.lua"], "failed: kept or pulled back an unused part")
  assert(disk["/nexus/config.json"] and disk["/nexus/meu.lua"] == "do jogador", "failed: touched the player's files")
  local told
  for _, s in ipairs(printed) do told = told or s:find("WebP", 1, true) end
  assert(told, "failed: nothing said about what was freed")
  fs.getFreeSpace = free_
end
out("INSTALL OK", n .. " in the core", before .. " -> " .. after .. " bytes")
