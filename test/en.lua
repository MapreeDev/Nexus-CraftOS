-- one pass in English over the home page, an error page, a relay error and navigator.language
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
settings.set("nexus.lang", "en")
local pages = {["https://site.test/lang"] = "<title>L</title><p id=p></p><script>document.getElementById('p').textContent = 'speaks ' + navigator.language</script>"}
http.get = function(o)
  local u = type(o) == "table" and o.url or o
  if not pages[u] then return nil, "Unknown host" end
  return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, getResponseCode = function() return 200 end,
    readAll = function() return pages[u] end, close = function() end}
end
http.request = function(o) Q[#Q + 1] = {"http_failure", o.url, "Unknown host"} return true end
-- the relay as a mod, refusing: the text comes from the code, not from the English after it
local asked = 0
nexus_relay = {request = function()
  asked = asked + 1
  Q[#Q + 1] = {"nexus_relay_response", asked, 502, "[youtube_bot_check] raw text of the relay"}
  return asked
end}
local function text() local r = {} for y = 1, PC.h do r[y] = PC.rows[y] and PC.rows[y][1] or "" end return table.concat(r, "\n") end
local function see(...)
  for _, s in ipairs{...} do assert(text():find(s, 1, true), "failed: no " .. s .. "\n" .. text()) end
end
local function typed(s)
  Q[#Q + 1] = {"mouse_click", 1, 25, 1}
  for c in s:gmatch(".") do Q[#Q + 1] = {"char", c} end
  Q[#Q + 1] = {"key", "enter"}
end
MON, MONS.right = nil, nil
local steps = {
  function() see("Search or open a site", "Files", "version ") typed("nowhere.test") end,
  function() see("Could not open", "Try again") typed("youtube.com") end,
  function() see("YouTube asked for confirmation") assert(not text():find("raw text", 1, true) and not text():find("[youtube", 1, true), "failed: relay message\n" .. text()) typed("https://site.test/lang") end,
  function() see("speaks en-US") settings.set("nexus.lang", "pt") typed("https://site.test/lang") end,
  function() see("speaks pt-BR") end,
}
local n, t = 0, os.clock()
function IDLE()
  if #Q > 0 then return table.remove(Q, 1) end
  if os.clock() - t < 0.4 then return {"nada"} end
  n, t = n + 1, os.clock()
  if not steps[n] then return nil end
  steps[n]()
  return table.remove(Q, 1) or {"nada"}
end
assert(loadfile("/nexus/web.lua"))()
assert(n > #steps, "failed: stopped early at step " .. n)
do -- the address bar searches the Wikipedia of the language
  settings.set("nexus.lang", "en")
  local W = assert(loadfile("src/nexus/webnet.lua"))()
  local u = W.normalize("w moon")
  assert(u == "https://en.wikipedia.org/w/index.php?search=moon", "failed: Wikipedia in English: " .. u)
end
print("EN OK")
