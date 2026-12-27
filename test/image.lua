-- address that returns an image becomes a page with the image, instead of an error
dofile("test/env.lua")
os.epoch = os.epoch or function() return os.time() * 1000 end
local W = assert(loadfile("src/nexus/webnet.lua"))(nil, assert(loadfile("src/nexus/sitedata.lua"))())
local kind
http = {checkURL = function() return true end}
local function reply() return {getResponseHeaders = function() return {["Content-Type"] = kind} end, getResponseCode = function() return 200 end,
  readAll = function() return "\137PNG" end, close = function() end} end
http.get = function() return reply() end
http.request = http.get
sleep = function() end
for _, k in ipairs{"image/png", "IMAGE/JPEG; q=1", "image/svg+xml", "image/webp"} do
  kind = k
  local b, t = W.get('https://a.com/x"y.png?a=1&b=2')
  assert(b and t == "text/html", k .. ": " .. tostring(t))
  assert(b:find('src="https://a.com/x&quot;y.png?a=1&amp;b=2"', 1, true), b)
end
kind = "image/avif"
local b, why = W.get("https://a.com/x.avif")
assert(not b and why:find("avif"), why)
kind = "application/zip"
assert(not W.get("https://a.com/x.zip"))
print("IMAGE OK")
-- video: by name it does not even download; by type it does not read the body
local W2 = assert(loadfile("src/nexus/webnet.lua"))(nil, assert(loadfile("src/nexus/sitedata.lua"))())
local gets, read, sent = 0, false, nil
http.get = function(o) gets = gets + 1 sent = o.headers
  return {getResponseHeaders = function() return {["Content-Type"] = kind} end, getResponseCode = function() return 200 end,
    readAll = function() read = true return "<p>oi" end, close = function() end} end
local page = W2.get("https://a.com/f.mp4?k=1&j=2")
assert(gets == 0 and page:find('<video src="https://a.com/f.mp4?k=1&amp;j=2">', 1, true), page)
for _, k in ipairs{"video/mp4", "application/vnd.apple.mpegurl"} do
  kind = k
  page = W2.get("https://a.com/assistir")
  assert(page:find("<video src=", 1, true) and not read, k)
end
kind = "text/html"
W2.get("https://a.com/p", nil, "https://a.com/antes?x=1#y")
assert(sent.Referer == "https://a.com/antes?x=1", tostring(sent.Referer))
W2.get("https://b.com/p", nil, "https://a.com/antes")
assert(sent.Referer == "https://a.com/", tostring(sent.Referer))
W2.get("http://b.com/p", nil, "https://a.com/antes")
assert(sent.Referer == nil, "https to http does not send")
W2.get("https://b.com/p")
assert(sent.Referer == nil)
print("MEDIA OK")
