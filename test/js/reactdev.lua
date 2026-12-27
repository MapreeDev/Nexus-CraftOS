-- real react.dev: hydrates without error, and the dark-theme button switches the background and back.
-- uses the copy in test/cache/reactdev (outside git); without it, the test is skipped:
--   index.html of https://react.dev/learn/managing-state and, by file name, its /_next/...js and .css
_ENV = _ENV or _G
if jit then jit.off() end
local DIR = "test/cache/reactdev/"
local probe = io.open(DIR .. "index.html")
if not probe then print("REACTDEV OK (skipped: no cache)") return end
probe:close()
io.stdout:setvbuf("line")
dofile("test/sim.lua")
if os.getenv("HOOK") then debug.sethook(function() if os.clock() > 8 then local R = {} io.write("---\n", debug.traceback():sub(1, 1500), "\n") end end, "", 3e8) end
if os.getenv("HOOK") then debug.sethook(function() if os.clock() > 3 then io.write("---\n", debug.traceback():sub(1, 1500), "\n") end end, "", 2e8) end
-- timers really expire (in the pure simulator the notice arrives at once and the loop never rests)
local timers, timerId, quiet, drawn, fired = {}, 0, nil, nil, 0
os.startTimer = function(s) timerId = timerId + 1 timers[timerId] = os.clock() + s return timerId end
os.cancelTimer = function(id) timers[id] = nil end
-- the simulator only calls IDLE with an empty queue: what marks "still working" is the event request
local queueEvent = os.queueEvent
os.queueEvent = function(...) quiet = nil return queueEvent(...) end
local base = "https://react.dev/learn/managing-state"
http.get = function(o)
  local path = o.url:gsub("[?#].*", "")
  local name = path == base and "index.html" or path:match("^https://react%.dev/_next/.-([^/]+)$")
  local f = name and io.open(DIR .. name, "rb")
  local b = f and f:read("*a") or ""
  if f then f:close() end
  local kind = name == "index.html" and "text/html" or name and name:find("css$") and "text/css" or "text/javascript"
  return {getResponseHeaders = function() return {["Content-Type"] = kind} end,
    readAll = function() return b end, getResponseCode = function() return f and 200 or 404 end, close = function() end}
end
-- a chunk the copy does not have (loaded on demand) never arrives: a 404 would be an error of the page's
local request = http.request
http.request = function(o) if o.url:find("/static/chunks/", 1, true) and http.get(o).getResponseCode() == 404 then return true end return request(o) end
local log, seen = {}, {}
fs.open = function(p) return {write = function(s)
  if p:find("js.log", 1, true) then
    local last = s:match(".*\n(error: .*)$") or s:match(".*\n(warn: .*)$") or s
    if not seen[s] then seen[s] = true log[#log + 1] = last if os.getenv("SHOW") then print(("[%.1fs] "):format(os.clock()) .. last:sub(1, 300)) end end
  end
end, close = function() end} end
MON = nil MONS.right = nil
PC.w, PC.h = 100, 40
local function screen()
  local t = {}
  for y = 1, PC.h do t[#t + 1] = PC.rows[y] and PC.rows[y][1] or "" end
  return table.concat(t, "\n")
end
local function fail(what)
  print(table.concat(log, "\n", math.max(1, #log - 12))) error("failed: " .. what .. "\n" .. screen(), 0)
end
-- average brightness of the page background area (0..255)
local function light()
  local sum, n = 0, 0
  for y = 3, PC.h - 1 do
    for c in PC.rows[y][3]:gmatch(".") do
      local v = PC.pal[tonumber(c, 16) + 1] or 0
      sum, n = sum + 0.3 * math.floor(v / 65536) + 0.59 * (math.floor(v / 256) % 256) + 0.11 * (v % 256), n + 1
    end
  end
  return sum / n
end
-- the theme button is an icon: looks up where the touch finds the aria-label
local api
local t0, mark, times = os.clock(), nil, {}
local function tapTheme(label)
  local x, y = api(label)
  if not x then fail("no button " .. label) end
  Q[#Q + 1] = {"mouse_click", 1, x, y}
end
local steps = {
  function() if light() < 160 then fail("should start light: " .. light()) end tapTheme("Use Dark Mode") end,
  function() if light() > 100 then fail("should darken: " .. light()) end tapTheme("Use Light Mode") end,
  function() if light() < 160 then fail("should lighten: " .. light()) end end,
}
local n, acted = 0, os.clock()
function IDLE()
  if not quiet then quiet = os.clock() end
  -- only advances with the page still: no draw for 3 s and no expired timer (or 8 s, if there is a loop of them)
  local idle = os.clock() - quiet
  if idle < 8 then
    for id, t in pairs(timers) do if os.clock() >= t then timers[id] = nil fired = fired + 1 return {"timer", id} end end
    if idle < 3 then return {"nada"} end
  end
  if os.getenv("SHOW") then print(("--- step %d (%.1fs, %d timers) brightness %.0f"):format(n + 1, (drawn or acted) - acted, fired, light())) print((screen():gsub("\n%s*\n", "\n"))) end
  times[#times + 1] = math.max(0, (drawn or acted) - acted)
  n = n + 1
  if not steps[n] then return nil end
  steps[n]()
  quiet, acted = nil, os.clock()
  return table.remove(Q, 1) or {"nada"}
end
-- keeps the last built page to find the controls
local page
local load_ = loadfile
loadfile = function(p, ...)
  local f, err = load_(p, ...)
  if not (f and p:find("engine/init.lua", 1, true)) then return f, err end
  return function(...)
    local M = f(...)
    local render = M.render
    M.render = function(...) local a = os.clock() page, quiet = render(...), nil drawn = os.clock() if os.getenv("SHOW") then print(("[%.1fs] draw %.2f s"):format(a, os.clock() - a)) end return page end
    return M
  end
end
function api(label)
  for _, c in ipairs(page and page.strip and page.strip.ctls or {}) do
    if c.n.attrs["aria-label"] == label then return c.a, c.b + 1 end
  end
end
local chunk = assert(loadfile("/nexus/web.lua"))
local ok, err = pcall(chunk, base)
if not ok then print(tostring(err)) print(table.concat(log, "\n")) os.exit(1) end
if n <= #steps then fail("stopped early") end
for _, l in ipairs(log) do
  if l:find("#4[12][0-9]") or l:find("^error") then fail("JavaScript error: " .. l:sub(1, 300)) end
end
print(("REACTDEV OK load %.1f s, darken %.1f s, lighten %.1f s"):format(times[1], times[2], times[3]))
