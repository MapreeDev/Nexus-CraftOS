-- endereco que devolve imagem vira pagina com a imagem, em vez de erro
local W = dofile("src/nexus/webnet.lua")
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
