-- HTML reader: a stray quote does not swallow the rest
local D = assert(loadfile("src/nexus/engine/dom.lua"))()
local function text(n, out) if n.text then out[#out + 1] = n.text end for _, c in ipairs(n.children or {}) do text(c, out) end return out end
for _, h in ipairs{
  [[<p class="a"">um</p><p title="x">dois</p>]],
  [[<p data-x=ab">um</p><p title="x">dois</p>]],
  [[<p " id=k>um</p><p title='x'>dois</p>]],
  [[<p href=a?q="b>um</p><p title="x">dois</p>]],
} do
  local root = D.parse(h, function(s) return s end)
  local got = table.concat(text(root, {}))
  assert(got == "umdois", "failed: " .. h .. " -> " .. got)
end
local root = D.parse([[<p title="a>b" alt = 'c>d'>ok</p>]], function(s) return s end)
assert(table.concat(text(root, {})) == "ok", "failed: > inside quotes")
print("HTML OK")
