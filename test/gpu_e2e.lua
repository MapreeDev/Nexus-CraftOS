-- src/nexus/gpu.lua contra um relay de verdade por HTTP (curl): o que o Lua escreve o Java entende, e o quadro volta
--   luajit test/gpu_e2e.lua http://127.0.0.1:PORTA     (GpuRelayTest com a placa de mentira; relay/gpu/test.sh com a de verdade)
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local base = assert(..., "uso: luajit test/gpu_e2e.lua URL")
local queue = {}
os.getComputerID = function() return 9 end
os.startTimer = function() return -1 end
settings = {get = function(k) if k == "nexus.tv" then return base end if k == "nexus.lang" then return "pt" end end}
local body, out = os.tmpname(), os.tmpname()
http = {request = function(o)
  local f = io.open(body, "wb") f:write(o.body or "") f:close()
  local p = io.popen(("curl -s -m 20 -X %s --data-binary @%s -o %s -w '%%{http_code}' '%s'"):format(o.method, body, out, o.url))
  local status = tonumber(p:read("*a"))
  p:close()
  local data = io.open(out, "rb"):read("*a")
  local r = {getResponseCode = function() return status end, readAll = function() return data end, close = function() end}
  queue[#queue + 1] = status < 400 and {"http_success", o.url, r} or {"http_failure", o.url, "erro", r}
end}
local function check(ok, what) if not ok then error("falhou: " .. tostring(what), 2) end end
local function pump(s) while #queue > 0 do s.event(table.remove(queue, 1)) end end

local G = assert(loadfile("/nexus/gpu.lua"))()
local opened
local s
s = G.open(nil, function(ok, why) opened = ok or why end)
pump(s)
check(opened == true, opened)
print("placa: " .. s.name)

local R, L = G.ref, G.list
local SHADER = [[
@vertex fn vs(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {
  var p = array<vec2f, 3>(vec2f(0, 0.9), vec2f(-0.9, -0.9), vec2f(0.9, -0.9));
  return vec4f(p[i], 0, 1);
}
@fragment fn fs() -> @location(0) vec4f { return vec4f(1, 0, 0, 1); }]]
s.push(L("canvas", 1, 320, 200, "bgra8unorm"))
s.push(L("shader", 2, SHADER))
s.push(L("rpipe", 3, {layout = "auto", vertex = {module = R(2)}, fragment = {module = R(2), targets = {{format = "bgra8unorm"}}}}))
s.push(L("view", 4, R(1), nil))
s.push(L("buffer", 5, {size = 8, usage = 9}, G.bytes("abcdefgh")))
s.push(L("submit", L(L(L("rp", {colorAttachments = {{view = R(4), loadOp = "clear", storeOp = "store", clearValue = L(0, 0, 1, 1)}}},
  L(L("pipeline", R(3)), L("draw", 3)))))))
s.push(L("read", R(5), 0, 8, 7))
local surface = G.surface()
surface.resize({{w = 30, h = 12}, {w = 10, h = 4}})
local answer
check(s.flush("&c=1&s=30x12,10x4&f=1&p=101010,f0f0f0", function(a, why) answer = a or why end), "flush")
pump(s)
check(type(answer) == "table", answer)
check(#answer.errors == 0, answer.errors[1])
check(answer.reads[7] == "abcdefgh", "leitura")
local changed, palette = surface.apply(answer.frame)
check(palette and next(changed) and #surface.palette == 48, "quadro")
check(surface.palette:sub(43) == "\16\16\16\240\240\240", "as cores da pagina ficam na paleta")
s.close()
pump(s)
os.remove(body) os.remove(out)
print("gpu e2e OK")
