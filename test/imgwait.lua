-- an image that arrives while another is decoded also shows (it used to come only after an F5 reload)
if jit then jit.off() end
dofile("test/sim.lua")
local shapes = {}
for i = 1, 4000 do shapes[i] = ('<circle cx="%d" cy="%d" r="9" fill="#ff0000"/>'):format(i % 100, i % 97) end
local body = {
  ["https://t.test/"] = "<title>t</title><style>body{margin:0;background:#fff}img{display:block;width:96px;height:96px}</style><img src=b.svg><img src=a.svg>",
  ["https://t.test/a.svg"] = '<svg viewBox="0 0 100 100">' .. table.concat(shapes) .. "</svg>",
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
local queue = os.queueEvent
os.queueEvent = function(e, ...)
  -- the reply for b arrives in the middle of decoding a
  if e == "img_tick" and held then Q[#Q + 1] = {"http_success", held, answer(held)} held = nil end
  return queue(e, ...)
end
MON = nil MONS.right = nil PC.w, PC.h = 40, 30
local start = os.clock()
function IDLE() if os.clock() - start < 1 then return {"nada"} end return nil end
assert(loadfile("/nexus/web.lua"))("https://t.test/")
assert(not held, "failed: the test did not get to decode")
assert(NOTES and NOTES:find("ok https://t.test/b.svg", 1, true), "failed: the image that arrived in the middle did not show\n" .. tostring(NOTES))
print("IMGWAIT OK")
