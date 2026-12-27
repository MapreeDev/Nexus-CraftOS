-- end to end: browser -> real relay -> local media server (relay/test.sh starts everything)
-- usage: luajit test/e2e.lua http://127.0.0.1:RELAY http://media.test:SITE/pagina
--      luajit test/e2e.lua http://127.0.0.1:RELAY disco ARQUIVO.mp4   (the video on the computer's disk)
dofile("test/sim_tv.lua")
local relay, page, movie = arg[1], arg[2], arg[3]
local open = io.open
fs = {open = function(path, mode)
  if movie and path == "video.mp4" and mode == "rb" then
    local f = assert(open(movie, "rb"))
    local data = f:read("*a")
    f:close()
    return {readAll = function() return data end, close = function() end}
  end
  return {write = function() end, close = function() end}
end, exists = function() return false end}
if movie then
  page = "local/arquivos"
  fs.list = function() return {"video.mp4"} end
  fs.isDir = function(p) return p == "" end
  fs.exists = function(p) return p == "video.mp4" or p == "" end
  fs.getSize = function() local f = assert(open(movie, "rb")) local n = f:seek("end") f:close() return n end
  local request = http.request
  http.request = function(o) return request(o) end
end
-- media.test is the local site (127.0.0.1; in the game it would be the computer itself)
for _, k in ipairs{"get", "request"} do
  local real = http[k]
  http[k] = function(o, ...)
    if type(o) == "table" then o.url = o.url:gsub("^http://media%.test", "http://127.0.0.1") else o = o:gsub("^http://media%.test", "http://127.0.0.1") end
    return real(o, ...)
  end
end
local function all(t) local r = {} for y = 1, t.h do r[#r + 1] = row(t, y) end return table.concat(r, "\n") end
local function img() local r = {} for y = 2, MON.h - 1 do r[#r + 1] = table.concat(MON.rows[y] or {}) end return table.concat(r) end
local first
step(3, function()
  for y = 1, MON.h do
    local x = row(MON, y):find(movie and "video.mp4" or "Tocar", 1, true)
    if x then Q[#Q + 1] = {"monitor_touch", "right", x, y} return end
  end
  error("no play button:\n" .. all(MON))
end)
step(1.5, function() assert(row(MON, 1):find("< ", 1, true), "player did not open:\n" .. all(MON)) first = img() end)
step(1.5, function()
  assert(img() ~= first, "image is frozen:\n" .. all(MON))
  assert(SPK.heard > 0, "no sound")
  Q[#Q + 1] = {"key", "backspace", false}
end)
step(1, function()
  assert(all(MON):find(movie and "video.mp4" or "Tocar", 1, true), "did not return to the page:\n" .. all(MON))
  print("E2E OK " .. page)
  os.exit(0)
end)
open_app(relay, page)
error("the browser exited before the end")
