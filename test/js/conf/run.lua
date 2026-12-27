-- casos minimos das falhas de conformidade: luajit test/js/conf/run.lua [dir-do-repo]
-- cada caso e um trecho que deve imprimir "ok"; sai com codigo 1 se algum falhar
local ROOT = arg[1] or "."
if not bit32 then
  local bit = require("bit")
  bit32 = {band = bit.band, bor = bit.bor, bxor = bit.bxor, bnot = bit.bnot, lshift = bit.lshift, rshift = bit.rshift, arshift = bit.arshift}
  for k, f in pairs(bit32) do bit32[k] = function(...) return f(...) % 4294967296 end end
end
table.unpack = table.unpack or unpack
if jit then jit.off() end
local DIR = ROOT .. "/src/nexus/js"
local cases = assert(loadfile((arg[0]:match("^(.*)/") or ".") .. "/cases.lua"))()
local pass = 0
-- casos "web" precisam de DOM: rodam numa pagina do navegador simulado, cada um
-- num <script>, e devolvem o resultado pelo endereco que pedem
local function inPage()
  local html, got = {"<body><p>x</p>"}, {}
  for i, c in ipairs(cases) do
    if c[1] == "web" then
      html[#html + 1] = "<script>(()=>{const say=(s)=>fetch('https://r.test/" .. i .. "/'+encodeURIComponent(s));" ..
        "const console={log:say};try{" .. c[3] .. "}catch(e){say(String(e))}})()</script>"
    end
  end
  local old = {loadfile, dofile, print}
  dofile(ROOT .. "/test/sim.lua")
  local lf = old[1]
  loadfile = function(p, ...) return lf((p:gsub("^/nexus", ROOT .. "/src/nexus"))) end
  fs = {open = function() return {write = function() end, close = function() end} end}
  http.get = function(o)
    local i, s = o.url:match("^https://r%.test/(%d+)/(.*)")
    if i then got[tonumber(i)] = s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end) end
    local b = i and "" or table.concat(html)
    return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return b end,
      getResponseCode = function() return 200 end, close = function() end}
  end
  MON, MONS.right = nil, nil
  local n = 0
  function IDLE() if #Q > 0 then return table.remove(Q, 1) end n = n + 1 if n < 500 then return {"nada"} end end
  assert(loadfile("/nexus/web.lua"))("https://exemplo.test/")
  loadfile, dofile = old[1], old[2]
  return got
end
local page = inPage()
for i, c in ipairs(cases) do
  local group, name, code, module = c[1], c[2], c[3], c.module
  local out = {}
  local ok, err = pcall(function()
    if group == "web" then out[1] = page[i] return end
    local R = assert(loadfile(DIR .. "/init.lua"))(DIR)
    R.log = function(_, text) out[#out + 1] = tostring(text) end
    local clock, begun = 1.7e12, os.clock()
    R.now = function() return clock end
    debug.sethook(function() if os.clock() - begun > 3 then error(setmetatable({m = "TIMEOUT"}, R.FATAL), 0) end end, "", 100000)
    local good, e = R.run(code, "caso.js", module)
    if not good then out[#out + 1] = tostring(e) end
    for _ = 1, 100 do
      R.jobs()
      local w = R.nextTimer()
      if not w then break end
      clock = clock + w
      R.runTimers()
    end
  end)
  debug.sethook()
  if not ok then out[#out + 1] = tostring(type(err) == "table" and err.m or err) end
  local got = table.concat(out, " | ")
  if c.syntax and got:find("^SyntaxError") then got = "ok" end
  if got == "ok" then pass = pass + 1
  else print(("FALHA [%s] %s: %s"):format(group, name, (got == "" and "(sem saida)" or got):sub(1, 140))) end
end
print(("%d ok, %d falhas"):format(pass, #cases - pass))
os.exit(pass == #cases and 0 or 1)
