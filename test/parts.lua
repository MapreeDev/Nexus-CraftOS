-- what is on demand is downloaded where it is used: node and doom commands, Doom button and WebP image
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local manifest = "base http://base/src/\nnexus/doom.lua 1:1\nnexus/tunnel.lua 1:1\nnexus/node/init.lua 1:1\nnexus/zap/server.js 1:1\nnexus/js/dom.lua 1:1\nnexus/lang/pt.lua 1:1\n"
fs = {
  combine = function(a, b) return a == "" and b or a .. "/" .. b end, getDir = function() return "" end,
  exists = function(p) return not (p == "/nexus/doom.lua" or p:find("^/nexus/node/") or p:find("^/nexus/zap/") or p == "/nexus/js/dom.lua" or p == "/nexus/lang/pt.lua") end,
  getFreeSpace = function() return 1e6 end, isDir = function() return false end, list = function() return {} end,
  open = function(p) if p == "/nexus/manifest" then return {readAll = function() return manifest end, close = function() end} end
    return {write = function() end, close = function() end} end,
}
http.get = function() return nil, "Could not connect" end
http.request = function() return true end

-- commands: without network, they say what is missing and do not break
for _, cmd in ipairs{"src/node.lua", "src/doom.lua", "src/zap.lua"} do
  local said = {}
  local env = setmetatable({printError = function(s) said[#said + 1] = s end, print = function() end,
    shell = {getRunningProgram = function() return cmd:match("[^/]+$") end}}, {__index = _G})
  env._ENV = env
  local lf = loadfile
  env.loadfile = function(p) return lf(p, "t", env) end
  local f = assert(io.open(cmd, "rb")) local src = f:read("*a") f:close()
  local chunk = assert(load(src, "@" .. cmd, "t", env))
  if setfenv then setfenv(chunk, env) end
  local ok, e = pcall(chunk)
  assert(ok, "failed: " .. cmd .. " broke: " .. tostring(e))
  assert(said[1] and said[1]:find("Sem rede"), "failed: " .. cmd .. " without the reason: " .. tostring(said[1]))
end

-- engine: WebP asks for the part on the first image, only once, and without it says why
local E = assert(loadfile("/nexus/engine/init.lua"))("src/nexus/engine")
local f = assert(io.open("test/webp/a.webp", "rb")) local webp = f:read("*a") f:close()
local asked = 0
E.need = function(key) assert(key == "webp") asked = asked + 1 return "sem a parte" end
local im, why = E.decode(webp, 10, 10, 10, 10)
assert(not im and why == "sem a parte", "failed: webp without the part: " .. tostring(why))
E.decode(webp, 10, 10, 10, 10)
assert(asked == 1, "failed: asked again: " .. asked)
E = assert(loadfile("/nexus/engine/init.lua"))("src/nexus/engine")
E.need = function() asked = asked + 1 end
assert(E.decode(webp, 10, 10, 10, 10), "failed: did not decode after downloading")

-- Doom button without the part and without network: warns on screen and the page goes on
MON = nil MONS.right = nil PC.w, PC.h = 51, 19
local n, t = 0, os.clock()
local function find(w) for y = 2, PC.h - 1 do local x = PC.rows[y] and PC.rows[y][1]:find(w, 1, true) if x then return x, y end end end
local steps = {
  function() local x, y = find("Doom") assert(x, "failed: no button") Q[#Q + 1] = {"mouse_click", 1, x + 1, y} end,
  function() assert(PC.rows[PC.h][1]:find("Sem rede para baixar o Doom", 1, true), "failed: no reason: " .. PC.rows[PC.h][1])
    assert(find("Arquivos"), "failed: the page did not come back")
    settings.set("nexus.lang", "en")
    local x, y = find("Idioma/Language") Q[#Q + 1] = {"mouse_click", 1, x, y} end,
  -- the other language cannot be downloaded: says why and keeps the one in use
  function() assert(PC.rows[PC.h][1]:find("Sem rede para baixar os textos", 1, true), "failed: " .. PC.rows[PC.h][1])
    assert(find("Arquivos") and settings.get("nexus.lang") == "en", "failed: language changed without its texts") end,
}
function IDLE()
  if #Q > 0 then return table.remove(Q, 1) end
  if os.clock() - t < 0.4 then return {"nada"} end
  n, t = n + 1, os.clock()
  if not steps[n] then return nil end
  steps[n]()
  return table.remove(Q, 1) or {"nada"}
end
assert(loadfile("/nexus/web.lua"))()
assert(n > #steps, "failed: stopped early")
settings.set("nexus.lang", "pt")

-- a page with scripts and no JavaScript engine and no network: says why and stays static
local get_ = http.get
http.get = function(o)
  if o.url == "https://site.test/" then
    local body = "<p>parado</p><script>document.body.textContent = 'rodou'</script>"
    return {getResponseCode = function() return 200 end, close = function() end,
      getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return body end}
  end
  return get_(o)
end
local said, quiet
function IDLE()
  if #Q > 0 then return table.remove(Q, 1) end
  if PC.rows[PC.h][1]:find("Sem rede para baixar", 1, true) then said = true return nil end
  quiet = quiet or os.clock()
  if os.clock() - quiet > 3 then return nil end
  return {"nada"}
end
assert(loadfile("/nexus/web.lua"))("https://site.test/")
assert(said, "failed: no reason on screen: " .. PC.rows[PC.h][1])
local shown
for y = 1, PC.h do if PC.rows[y] and PC.rows[y][1]:find("parado", 1, true) then shown = true end end
assert(shown, "failed: the static page is gone")
print("PARTS OK")
