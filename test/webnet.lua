-- toda funcao de webnet usada em src/ existe; enderecos e texto
local W = dofile("src/nexus/webnet.lua")
for _, n in ipairs{"web", "tv"} do
  local s = io.open("src/nexus/" .. n .. ".lua", "rb"):read("*a")
  for k in s:gmatch("%f[%w]W%.([%a_]+)") do assert(type(W[k]) == "function", "webnet nao exporta " .. k) end
end
assert(W.decode("a\195\167\195\163o") == "a\231\227o")
assert(W.entities("a&amp;b &#233;") == "a&b \233")
assert(W.resolve("https://a.com/x/y?q=1", "z.html") == "https://a.com/x/z.html")
assert(W.resolve("https://a.com/x", "//b.com/c") == "https://b.com/c")
assert(W.resolve("https://a.com/x", "javascript:alert(1)") == nil)
assert(W.normalize("neotrip.ai") == "https://neotrip.ai")
print("WEBNET OK")
