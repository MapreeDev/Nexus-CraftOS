-- every webnet function used in src/ exists; addresses and text
dofile("test/env.lua")
local W = dofile("src/nexus/webnet.lua")
for _, n in ipairs{"web", "tv"} do
  local s = io.open("src/nexus/" .. n .. ".lua", "rb"):read("*a")
  for k in s:gmatch("%f[%w]W%.([%a_]+)") do assert(type(W[k]) == "function", "webnet does not export " .. k) end
end
assert(W.decode("a\195\167\195\163o") == "a\231\227o")
assert(W.entities("a&amp;b &#233;") == "a&b \233")
assert(W.resolve("https://a.com/x/y?q=1", "z.html") == "https://a.com/x/z.html")
assert(W.resolve("https://a.com/x", "//b.com/c") == "https://b.com/c")
assert(W.resolve("https://a.com/x", "javascript:alert(1)") == nil)
-- a site address always has a path: Next.js compares location.href with its own and drops the page without it
assert(W.normalize("shop.test") == "https://shop.test/")
assert(W.normalize("http://shop.test:80?a=/b") == "http://shop.test:80/?a=/b")
assert(W.normalize("shop.test/a") == "https://shop.test/a")
assert(W.resolve("https://a.test/x", "https://shop.test") == "https://shop.test/")
assert(W.resolve("https://a.test/x", "//shop.test?q") == "https://shop.test/?q")
-- symbols the game font has, rare accented letters, icons and emoji
assert(W.decode("\226\137\161 \226\134\146 \226\150\188 \226\156\147 \226\152\133") == "= \26 \31 \251 *", W.decode("\226\134\146"))
assert(W.decode("\197\161\196\141\197\141") == "sco")
assert(W.decode("\240\159\154\128 oi \240\159\152\128") == "\4 oi \1")
assert(W.decode("\240\159\145\141\240\159\143\189!") == "\4!", "skin tone does not count")
assert(W.decode("\238\128\128x") == "x", "icon font disappears")
assert(W.entities("&#128640;&rarr;&#8593;") == "\4\26\24")
-- a cut sequence stays as it came; a stray continuation byte too
assert(W.decode("\226\134x \195\167\167 \128") == "\226\134x \231\167 \128")
print("WEBNET OK")
