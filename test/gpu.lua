-- WebGPU in the page, with a fake card in place of nexus_gpu: no config, an address that does not
-- answer, drawing on the canvas, keys, touch, a drop in the middle and the guard against asking again
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local G = assert(loadfile("/nexus/gpu.lua"))()
local function check(ok, what) if not ok then error("failed: " .. tostring(what), 2) end end

-- the wire: what Lua writes, Lua reads back (the Java side checks the same format in GpuRelayTest)
do
  local v = G.decode(G.encode{a = G.list(1.5, "x", nil, true, false), b = {c = -7}})
  check(v.a[1] == 1.5 and v.a[2] == "x" and v.a[3] == nil and v.a[4] == true and v.a[5] == false and v.b.c == -7, "wire")
  check(G.encode(G.ref(7)) == "r\7\0\0\0" and G.encode(G.bytes("\0\255")) == "b\2\0\0\0\0\255", "ref and bytes")
  -- the Java side parses numbers with Double.parseDouble
  check(G.encode(1 / 0) == "dInfinity\0" and G.encode(-1 / 0) == "d-Infinity\0" and G.encode(0 / 0) == "dNaN\0", "non finite numbers")
  check(G.encode{} == "m\0\0\0\0" and G.encode(G.list()) == "a\0\0\0\0", "empty")
end

keys.getName = function(k) return k end
-- fake clock: a timer only fires when nothing else is queued (the simulator's fires at once)
local clock, later, timers = 0, {}, 0
os.epoch = function() clock = clock + 0.001 return clock * 1000 end
os.startTimer = function(d)
  timers = timers + 1
  later[#later + 1] = {clock + d, timers}
  return timers
end
local function idle()
  local first
  for i, t in ipairs(later) do if not first or t[1] < later[first][1] then first = i end end
  if not first then return {"nada"} end
  local t = table.remove(later, first)
  clock = math.max(clock, t[1])
  return {"timer", t[2]}
end
MON = nil MONS.right = nil

local function u32(n) return string.char(n % 256, math.floor(n / 256) % 256, math.floor(n / 65536) % 256, math.floor(n / 16777216) % 256) end
local PALETTE = "\255\0\0" .. "\0\0\255" .. ("\0\0\0"):rep(12) .. "\255\255\255" .. "\0\0\0"
-- a full frame: every letter \141, red on blue
local function frame(query)
  local out = {}
  for w, h in (query:match("&s=([%dx,]+)") or ""):gmatch("(%d+)x(%d+)") do
    out[#out + 1] = "\1" .. PALETTE .. string.char(tonumber(h))
    for y = 0, tonumber(h) - 1 do
      out[#out + 1] = string.char(y, 0, tonumber(w)) .. ("\141"):rep(w) .. ("0"):rep(w) .. ("1"):rep(w)
    end
  end
  return table.concat(out)
end

local mode, asked, batches, seq = "ok", {}, {}, 0
nexus_gpu = {request = function(path, body)
  seq = seq + 1
  asked[#asked + 1] = path
  local status, answer
  if path == "/gpu/open" then
    if mode == "mudo" then return seq end -- address that does not answer
    if mode == "403" then status, answer = 403, "WebGPU desligado no servidor"
    else status, answer = 200, ("a"):rep(32) .. " Placa de Teste" end
  elseif path:find("/gpu/b?", 1, true) then
    if mode == "cai" then status, answer = 410, "a placa parou"
    else
      local commands = G.decode(body)
      batches[#batches + 1] = {path = path, commands = commands}
      local reads = {}
      for _, c in ipairs(commands) do if c[1] == "read" then reads[#reads + 1] = G.list(c[5], G.bytes(("\0\0\128\63"):rep(c[4] / 4))) end end
      local head = G.encode{errors = G.list(), reads = G.array(reads, #reads)}
      status, answer = 200, u32(#head) .. head .. frame(path)
    end
  else status, answer = 200, "ok" end
  os.queueEvent("nexus_gpu_response", seq, status, answer)
  return seq
end}

local PAGE = [[<title>gpu</title><body>
<canvas id=c width=200 height=96></canvas>
<p id=out>.</p>
<script>
const say = s => fetch('https://r.test/' + encodeURIComponent(s))
;(async () => {
  // libraries read the canvas size before they touch navigator.gpu
  say('early ' + document.querySelector('canvas').width + ' ' + document.createElement('canvas').height)
  if (!navigator.gpu) return say('no api')
  const t0 = Date.now()
  const adapter = await navigator.gpu.requestAdapter()
  if (!adapter) { say('null'); const again = await navigator.gpu.requestAdapter(); return say('de novo ' + again) }
  const device = await adapter.requestDevice()
  device.lost.then(i => { say('perdido ' + i.reason); document.getElementById('out').textContent = 'viva'; setTimeout(() => say('segue'), 0) })
  const canvas = document.querySelector('canvas'), context = canvas.getContext('webgpu')
  const format = navigator.gpu.getPreferredCanvasFormat()
  context.configure({device, format})
  say('canvas ' + canvas.width + 'x' + canvas.height + ' ' + (canvas.clientWidth > 0))
  const module = device.createShaderModule({code: 'shader \u00e9'})
  const pipeline = device.createRenderPipeline({layout: 'auto', vertex: {module}, fragment: {module, targets: [{format}]}})
  const vb = device.createBuffer({size: 16, usage: GPUBufferUsage.VERTEX, mappedAtCreation: true})
  new Float32Array(vb.getMappedRange()).set([1, 2, 3, 4]); vb.unmap()
  const ub = device.createBuffer({size: 8, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST})
  const rb = device.createBuffer({size: 8, usage: GPUBufferUsage.MAP_READ | GPUBufferUsage.COPY_DST})
  let frames = 0
  function draw() {
    device.queue.writeBuffer(ub, 0, new Float32Array([frames, 1]))
    const group = device.createBindGroup({layout: pipeline.getBindGroupLayout(0), entries: [{binding: 0, resource: {buffer: ub}}]})
    const e = device.createCommandEncoder()
    const pass = e.beginRenderPass({colorAttachments: [{view: context.getCurrentTexture().createView(), loadOp: 'clear', storeOp: 'store', clearValue: [0, 0, 0, 1]}]})
    pass.setPipeline(pipeline); pass.setBindGroup(0, group); pass.setVertexBuffer(0, vb); pass.draw(3); pass.end()
    device.queue.submit([e.finish()])
    if (++frames === 3) rb.mapAsync(GPUMapMode.READ).then(() => say('lido ' + new Float32Array(rb.getMappedRange())[0]))
    requestAnimationFrame(draw)
  }
  requestAnimationFrame(draw)
  addEventListener('keydown', e => say('down ' + e.key + ' ' + e.code))
  addEventListener('keyup', e => say('up ' + e.key))
  canvas.addEventListener('click', e => say('click ' + (e.offsetX > 0 && e.offsetX < 200) + ' ' + (e.offsetY >= 0 && e.offsetY < 96)))
})().catch(e => say('error ' + e.message))
</script>]]

local said = {}
http.get = function(o)
  local s = o.url:match("^https://r%.test/(.*)$")
  if s then said[#said + 1] = (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end
  local body = s and "ok" or PAGE
  return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return body end,
    getResponseCode = function() return 200 end, close = function() end}
end
local function heard(what) for _, s in ipairs(said) do if s == what then return true end end end
local function all() return table.concat(said, " | ") .. " || " .. table.concat(asked, " ") end

-- runs the page until "until_" says it is done; step may act in the middle
local function visit(until_, step)
  said, asked, batches = {}, {}, {}
  Q, later = {}, {}
  local n = 0
  function IDLE()
    if #Q > 0 then return table.remove(Q, 1) end
    n = n + 1
    if until_() or n > 3000 then return nil end
    if step then step(n) end
    return table.remove(Q, 1) or idle()
  end
  assert(loadfile("/nexus/web.lua"))("https://exemplo.test/")
end
local function screen() local t = {} for y = 1, PC.h do t[#t + 1] = PC.rows[y] and PC.rows[y][1] or "" end return table.concat(t, "\n") end

-- 1. no relay at all: null at once, no request
local api = nexus_gpu
nexus_gpu = nil
visit(function() return heard("de novo null") end)
check(heard("null") and heard("de novo null"), "no config: " .. all())
nexus_gpu = api

-- 2. the relay refuses: null, and the answer is kept
mode = "403"
visit(function() return heard("de novo null") end)
check(heard("null") and heard("de novo null"), "disabled: " .. all())
check(#asked == 1, "only one request: " .. all())

-- 3. nobody answers: the clock gives up
mode = "mudo"
visit(function() return heard("null") end)
check(heard("null"), "silent: " .. all())

-- 4. with a card: the canvas shows, frames keep coming, keys and touch arrive
mode = "ok"
local pressed, tapped, drawn, palette
visit(function() return tapped and heard("click true true") and heard("up w") and #batches >= 6 end, function()
  if heard("lido 1") and not pressed then
    pressed = true
    drawn, palette = screen(), {PC.pal[1], PC.pal[2]}
    Q[#Q + 1] = {"key", "w"}
    Q[#Q + 1] = {"char", "w"}
    Q[#Q + 1] = {"key_up", "w"}
  elseif pressed and heard("up w") and not tapped then
    for y = 1, PC.h do
      local x = PC.rows[y] and PC.rows[y][1]:find("\141\141\141", 1, true)
      if x then tapped = true Q[#Q + 1] = {"mouse_click", 1, x + 1, y} break end
    end
  end
end)
check(heard("early 200 150"), "canvas size before navigator.gpu: " .. all())
check(heard("canvas 200x96 true"), "canvas: " .. all())
check(drawn and drawn:find("\141\141\141\141\141\141\141\141\141\141", 1, true), "the frame is on screen:\n" .. tostring(drawn) .. all())
check(palette[1] == 0xff0000 and palette[2] == 0x0000ff, "the palette is the frame's")
check(heard("lido 1"), "mapAsync: " .. all())
check(heard("down w KeyW") and heard("up w"), "keys: " .. all())
check(not screen():find("yt ", 1, true), "the letter did not open the search")
check(heard("click true true"), "touch: " .. all())
local names, groups = {}, 0
for _, b in ipairs(batches) do
  for _, c in ipairs(b.commands) do
    names[c[1]] = (names[c[1]] or 0) + 1
    if c[1] == "shader" then check(c[3] == "shader \195\169", "wgsl in UTF-8") end
    if c[1] == "buffer" and c[4] then check(#c[4] == 16 and c[4]:sub(1, 4) == "\0\0\128\63", "mappedAtCreation") end
  end
end
check(names.canvas == 1 and names.shader == 1 and names.rpipe == 1 and names.view == 1 and names.group == 1 and names.buffer == 3,
  "objects created only once: " .. (names.view or 0) .. " views, " .. (names.group or 0) .. " groups")
check(names.submit >= 5 and names.write >= 5, "consecutive frames")
local asking
for _, b in ipairs(batches) do asking = asking or b.path:find("&s=%d+x%d+.-&p=%x%x%x%x%x%x,%x%x%x%x%x%x") end
check(asking, batches[1].path)
check(asked[#asked]:find("/gpu/close?k=", 1, true), "closes on exit: " .. asked[#asked])

-- 5. the card drops with the page open
mode = "ok"
local broke
visit(function() return heard("segue") end, function()
  if #batches >= 3 and not broke then broke = true mode = "cai" end
end)
check(heard("perdido unknown") and heard("segue"), "drop: " .. all())
check(screen():find("viva", 1, true), "the page keeps going:\n" .. screen())

-- 6. scrolling moves the canvas with the page
mode = "ok"
local short = PAGE
PAGE = PAGE:gsub('<canvas id=c', '<p>top</p><canvas id=c') .. "<p>x</p>" .. ("<p>filler</p>"):rep(30)
local function canvasRow() for y = 1, PC.h do if PC.rows[y] and PC.rows[y][1]:find("\141\141\141\141", 1, true) then return y end end end
local before, after, scrolled
visit(function() return after ~= nil end, function()
  if heard("lido 1") and not scrolled then before, scrolled = canvasRow(), #batches Q[#Q + 1] = {"mouse_scroll", 1, 5, 5}
  elseif scrolled and #batches > scrolled + 3 then after = canvasRow() or 0 end
end)
check(before and after and after > 0 and after < before, "scroll: " .. tostring(before) .. " -> " .. tostring(after))
PAGE = short

print("gpu OK")
