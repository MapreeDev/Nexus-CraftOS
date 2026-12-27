-- a remount asked for by one photo (it brought its own size) survives while others are still on the way
if jit then jit.off() end
dofile("test/sim.lua")
local body = {
  ["https://t.test/"] = "<title>t</title><style>body{margin:0}img{display:block}#b{width:12px;height:12px}</style><img src=a.svg><img id=b src=b.svg><p>END</p>",
  ["https://t.test/a.svg"] = '<svg xmlns="http://www.w3.org/2000/svg" width="48" height="180"><rect width="48" height="180" fill="#ff0000"/></svg>',
  ["https://t.test/b.svg"] = '<svg viewBox="0 0 10 10"><rect width="10" height="10" fill="#0000ff"/></svg>',
}
local function answer(u) return {getResponseHeaders = function() return {["Content-Type"] = u:find("svg") and "image/svg+xml" or "text/html"} end,
  readAll = function() return body[u] end, getResponseCode = function() return 200 end, close = function() end} end
http.get = function(o) return answer(o.url) end
local held
http.request = function(o)
  if o.url:find("b.svg", 1, true) then held = o.url else Q[#Q + 1] = {"http_success", o.url, answer(o.url)} end
  return true
end
MON = nil MONS.right = nil PC.w, PC.h = 40, 30
local function row() for y = 2, PC.h - 1 do if PC.rows[y] and PC.rows[y][1]:find("END", 1, true) then return y end end end
local start = os.clock()
function IDLE()
  -- only now, with the first photo decoded, the second one arrives
  if held then local u = held held = nil return {"http_success", u, answer(u)} end
  if os.clock() - start < 1 then return {"nada"} end
  return nil
end
assert(loadfile("/nexus/web.lua"))("https://t.test/")
assert(not held, "failed: the second photo was never asked for")
local y = row()
assert(not y or y > 12, "failed: the first photo did not get its own size: END at row " .. tostring(y))
print("IMGSIZE OK")
