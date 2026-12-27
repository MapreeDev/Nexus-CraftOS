-- navigator.gpu: WebGPU na pagina. Os comandos vao em lote para a placa (gpu.lua) e o quadro volta em
-- letras, desenhado no lugar do <canvas>. So carrega quando a pagina toca em navigator.gpu.
--   return function(R, D, env) -> {event, pump, palette, draw, input, click, stop}
-- env: G (gpu.lua), api (nexus_gpu), post(tarefa na corrotina dos scripts), views(), boxes(pg), page(),
--      target() (no com foco), colors(view, strip), redraw(), changed() (o DOM mudou), raw(bytes), log(nivel, texto)
return function(R, D, env)
local G, NULL, FN, hidden, newobj = env.G, R.NULL, R.FN, R.hidden, R.newobj
local floor, max, min, char, byte, unpack, concat = math.floor, math.max, math.min, string.char, string.byte, table.unpack or unpack, table.concat
local global, HOST = R.global, R.HOST
local list, ref, bytes = G.list, G.ref, G.bytes
local FRAME = 50 -- ms entre quadros: 20 por segundo

local M = {}
local session          -- a placa (uma por pagina)
local objects = setmetatable({}, {__mode = "k"}) -- objeto JS -> {id=, ...}
local nextId, cache = 1, {}
local canvas           -- o <canvas> configurado (o primeiro visivel manda)
local surface = G.surface()
local reads, waiting, scopes, open = {}, {}, {}, {} -- mapAsync, fim do lote, popErrorScope
local rafs, rafId, sent, rafTimer, running = {}, 0, 0, nil, false
local device           -- o objeto do dispositivo atual
local losers = {}      -- quem resolve device.lost
local opening          -- {s = sessao abrindo, quem espera}

local function post(f) env.post(f) end
local function new(id) if id then return id end nextId = nextId + 1 return nextId end
local function now() return os.epoch("utc") end
local function S(o, k, v) R.S(o, k, v) end
local function get(o, k) if o == nil or o == NULL then return nil end local v = R.G(o, k) if v == NULL then return nil end return v end
local function obj(t) local o = newobj(R.ObjectProto) for k, v in pairs(t or {}) do S(o, k, v) end return o end
local function arr(t) return R.newarr(t, #t) end
local function fail(what) R.typeError(what) end
local function info(o, kind)
  local i = o and objects[o]
  if not i or kind and i.kind ~= kind then fail("objeto do WebGPU inv\225lido: " .. (kind or "?")) end
  return i
end
local function promise(value)
  local p, res = R.deferred()
  res(value)
  return p
end

-- ===== bytes: ArrayBuffer e matrizes tipadas <-> string, em blocos (sem elemento a elemento) =====
local function view(v)
  local h = type(v) == "table" and rawget(v, HOST)
  if not h then return end
  if h.kind == "ArrayBuffer" then return h.b, 0, h.n, 1
  elseif h.kind == "TypedArray" then return rawget(h.buf, HOST).b, h.off, h.len, h.ty.size
  elseif h.kind == "DataView" then return h.b, h.off, h.len, 1 end
end
-- from e n em elementos, como em writeBuffer
local function read(v, from, n)
  local b, off, len, size = view(v)
  if not b then fail("esperava um ArrayBuffer") end
  from = from or 0
  n = n or len - from
  if from < 0 or n < 0 or from + n > len then R.throw("RangeError", "fora do buffer") end
  local a, z, out = off + from * size + 1, off + (from + n) * size, {}
  for i = a, z, 4096 do out[#out + 1] = char(unpack(b, i, min(z, i + 4095))) end
  return concat(out)
end
local function buffer(data, size)
  local ArrayBuffer = R.G(global, "ArrayBuffer")
  local out = R.construct(ArrayBuffer, ArrayBuffer, size)
  local b = rawget(out, HOST).b
  if data then
    for i = 1, min(size, #data), 4096 do
      local part = {byte(data, i, min(size, #data, i + 4095))}
      for j = 1, #part do b[i + j - 1] = part[j] end
    end
  end
  return out
end

-- ===== descritores: objeto JS -> o que vai no lote =====
local function conv(v, depth)
  if v == nil or v == NULL then return nil end
  local t = type(v)
  if t == "number" or t == "boolean" or t == "string" then return v end
  local i = objects[v]
  if i then return ref(i.id) end
  if view(v) then return bytes(read(v)) end
  if (depth or 0) > 12 then fail("descritor fundo demais") end
  local out = {}
  local mt = getmetatable(v)
  if mt and mt.arr then
    local n = R.G(v, "length")
    if n > 4096 then fail("lista grande demais") end
    for k = 0, n - 1 do out[k + 1] = conv(R.G(v, k), (depth or 0) + 1) end
    return G.array(out, n)
  end
  for _, k in ipairs(R.ownKeys(v)) do
    if type(k) == "string" and k ~= "label" then out[k] = conv(R.G(v, k), (depth or 0) + 1) end
  end
  return out
end

-- ===== objetos =====
local protos = {}
local function proto(kind, methods)
  local p = newobj(R.ObjectProto)
  for name, f in pairs(methods) do hidden(p, name, FN(f, name, 1)) end
  protos[kind] = p
  return p
end
local function make(kind, i, fields)
  local o = newobj(protos[kind] or R.ObjectProto)
  i.kind = kind
  i.id = new(i.id)
  objects[o] = i
  S(o, "label", "")
  for k, v in pairs(fields or {}) do S(o, k, v) end
  return o, i
end
local function push(...) session.push(list(...)) end
-- o mesmo descritor devolve o mesmo objeto: pagina que cria grupo ou vista a cada quadro nao acumula
local function once(key, kind, command, ...)
  local found = cache[key]
  if found then return found end
  local o, i = make(kind, {})
  push(command, i.id, ...)
  cache[key] = o
  return o
end
local function shared(kind, command)
  return function(_, desc)
    local d = conv(desc)
    return once(command .. G.encode(d), kind, command, d)
  end
end
local function release(o)
  local i = objects[o]
  if not i or i.dead or not session then return end
  i.dead = true
  push("destroy", ref(i.id))
end

proto("texture", {
  createView = function(this, desc)
    local i, d = info(this, "texture"), conv(desc)
    if d and next(d) == nil then d = nil end
    return once("view" .. i.id .. (d and G.encode(d) or ""), "view", "view", ref(i.id), d)
  end,
  destroy = function(this) release(this) end,
})
local function texture(i, desc)
  local size = desc.size
  local w, h, d = size.width or size[1], size.height or size[2] or 1, size.depthOrArrayLayers or size[3] or 1
  return make("texture", i, {width = w, height = h, depthOrArrayLayers = d, format = desc.format, usage = desc.usage,
    mipLevelCount = desc.mipLevelCount or 1, sampleCount = desc.sampleCount or 1, dimension = desc.dimension or "2d"})
end

-- ----- buffers -----
local function emitBuffer(i, data)
  if i.sent then return end
  i.sent = true
  push("buffer", i.id, {size = i.size, usage = i.usage}, data and bytes(data) or nil)
end
proto("buffer", {
  mapAsync = function(this, mode, offset, size)
    local i = info(this, "buffer")
    offset = offset or 0
    size = size or i.size - offset
    if offset < 0 or size < 0 or offset + size > i.size then R.throw("RangeError", "mapAsync fora do buffer") end
    local p, res, rej = R.deferred()
    S(this, "mapState", "pending")
    if mode == 2 then -- escrita: a memoria nasce zerada aqui e vai no unmap
      i.map = {offset = offset, size = size, write = true}
      S(this, "mapState", "mapped")
      res()
    else
      local rid = new()
      push("read", ref(i.id), offset, size, rid)
      reads[rid] = function(data, why)
        if not data then S(this, "mapState", "unmapped") rej(R.mkerr("Error", why)) return end
        i.map = {offset = offset, size = size, data = data}
        S(this, "mapState", "mapped")
        res()
      end
    end
    return p
  end,
  getMappedRange = function(this, offset, size)
    local i = info(this, "buffer")
    local m = i.map
    if not m then fail("o buffer n\227o est\225 mapeado") end
    offset = offset or m.offset
    size = size or m.offset + m.size - offset
    if offset < m.offset or size < 0 or offset + size > m.offset + m.size then R.throw("RangeError", "fora do mapeado") end
    local out = buffer(m.data and m.data:sub(offset - m.offset + 1, offset - m.offset + size), size)
    m.ranges = m.ranges or {}
    m.ranges[#m.ranges + 1] = {offset, out}
    return out
  end,
  unmap = function(this)
    local i = info(this, "buffer")
    local m = i.map
    if not m then return end
    i.map = nil
    S(this, "mapState", "unmapped")
    if not m.write then return end
    if m.creation then
      local parts, at = {}, 0
      table.sort(m.ranges or {}, function(a, b) return a[1] < b[1] end)
      for _, r in ipairs(m.ranges or {}) do
        local data = read(r[2])
        if r[1] >= at then
          parts[#parts + 1] = ("\0"):rep(r[1] - at) .. data
          at = r[1] + #data
        end
      end
      emitBuffer(i, concat(parts))
    else
      for _, r in ipairs(m.ranges or {}) do push("write", ref(i.id), r[1], bytes(read(r[2]))) end
    end
  end,
  destroy = function(this)
    local i = info(this, "buffer")
    if i.sent then release(this) end
  end,
})

-- ----- passes e encoder -----
local function op(this, ...)
  local i = objects[this]
  if not i or not i.ops or i.done then fail("passo j\225 encerrado") end
  i.ops[#i.ops + 1] = list(...)
end
local function offsets(data, start, length)
  if data == nil or data == NULL then return nil end
  local out, n = {}, length or R.G(data, "length")
  for k = 0, n - 1 do out[k + 1] = R.G(data, (start or 0) + k) end
  return G.array(out, n)
end
local common = {
  setPipeline = function(this, p) op(this, "pipeline", ref(info(p).id)) end,
  setBindGroup = function(this, index, group, ...) op(this, "group", index, ref(info(group, "group").id), offsets(...)) end,
  ["end"] = function(this) local i = objects[this] i.done = true end,
  pushDebugGroup = function() end, popDebugGroup = function() end, insertDebugMarker = function() end,
}
local function pass(methods) for k, v in pairs(common) do methods[k] = v end return methods end
proto("render", pass{
  setVertexBuffer = function(this, slot, b, offset, size)
    if b == nil or b == NULL then return end
    op(this, "vbuf", slot, ref(info(b, "buffer").id), offset, size)
  end,
  setIndexBuffer = function(this, b, format, offset, size) op(this, "ibuf", ref(info(b, "buffer").id), format, offset, size) end,
  draw = function(this, v, n, fv, fi) op(this, "draw", v, n, fv, fi) end,
  drawIndexed = function(this, v, n, fi, base, first) op(this, "indexed", v, n, fi, base, first) end,
  drawIndirect = function(this, b, offset) op(this, "indirect", ref(info(b, "buffer").id), offset) end,
  drawIndexedIndirect = function(this, b, offset) op(this, "iindirect", ref(info(b, "buffer").id), offset) end,
  setViewport = function(this, x, y, w, h, a, z) op(this, "viewport", x, y, w, h, a, z) end,
  setScissorRect = function(this, x, y, w, h) op(this, "scissor", x, y, w, h) end,
  setBlendConstant = function(this, color) op(this, "blend", conv(color)) end,
  setStencilReference = function(this, v) op(this, "stencilref", v) end,
})
proto("compute", pass{
  dispatchWorkgroups = function(this, x, y, z) op(this, "dispatch", x, y, z) end,
  dispatchWorkgroupsIndirect = function(this, b, offset) op(this, "dispatchind", ref(info(b, "buffer").id), offset) end,
})
local function buf(o) return ref(info(o, "buffer").id) end
proto("encoder", {
  beginRenderPass = function(this, desc)
    local ops = {}
    op(this, "rp", conv(desc), ops)
    return (make("render", {ops = ops}))
  end,
  beginComputePass = function(this)
    local ops = {}
    op(this, "cp", ops)
    return (make("compute", {ops = ops}))
  end,
  copyBufferToBuffer = function(this, a, ao, b, bo, size)
    -- a forma curta: copyBufferToBuffer(origem, destino, tamanho)
    if type(ao) == "table" then op(this, "b2b", buf(a), 0, buf(ao), 0, b or info(a, "buffer").size)
    else op(this, "b2b", buf(a), ao, buf(b), bo, size or info(a, "buffer").size - ao) end
  end,
  copyBufferToTexture = function(this, a, b, size) op(this, "b2t", conv(a), conv(b), conv(size)) end,
  copyTextureToBuffer = function(this, a, b, size) op(this, "t2b", conv(a), conv(b), conv(size)) end,
  copyTextureToTexture = function(this, a, b, size) op(this, "t2t", conv(a), conv(b), conv(size)) end,
  clearBuffer = function(this, b, offset, size) op(this, "clear", buf(b), offset or 0, size) end,
  finish = function(this)
    local i = info(this, "encoder")
    i.done = true
    return (make("commands", {ops = i.ops}))
  end,
  pushDebugGroup = function() end, popDebugGroup = function() end, insertDebugMarker = function() end,
})

-- ----- fila -----
proto("queue", {
  submit = function(_, buffers)
    local out = {}
    for k = 0, R.G(buffers, "length") - 1 do out[#out + 1] = info(R.G(buffers, k), "commands").ops end
    push("submit", G.array(out, #out))
    if canvas then canvas.drawn = true end
  end,
  writeBuffer = function(_, b, offset, data, from, n)
    push("write", buf(b), offset, bytes(read(data, from, n)))
  end,
  writeTexture = function(_, destination, data, layout, size)
    push("writetex", conv(destination), bytes(read(data)), conv(layout), conv(size))
  end,
  copyExternalImageToTexture = function(_, source, destination)
    local image = objects[get(source, "source")]
    if not image or image.kind ~= "image" then fail("copyExternalImageToTexture: s\243 de createImageBitmap") end
    push("image", conv(destination), bytes(image.data), get(source, "flipY") and true or false)
  end,
  onSubmittedWorkDone = function()
    local p, res = R.deferred()
    waiting[#waiting + 1] = res
    return p
  end,
})

-- ----- pipelines e o resto do dispositivo -----
proto("pipeline", {
  getBindGroupLayout = function(this, index)
    local i = info(this, "pipeline")
    return once("auto" .. i.id .. "." .. index, "layout", "autolayout", ref(i.id), index)
  end,
})
proto("shader", {getCompilationInfo = function() return promise(obj{messages = arr{}}) end})
local function pipeline(command)
  return function(_, desc)
    local o, i = make("pipeline", {})
    push(command, i.id, conv(desc))
    return o
  end
end
local LIMITS = {maxTextureDimension1D = 4096, maxTextureDimension2D = 4096, maxTextureDimension3D = 2048, maxTextureArrayLayers = 256,
  maxBindGroups = 4, maxBindingsPerBindGroup = 1000, maxDynamicUniformBuffersPerPipelineLayout = 8, maxDynamicStorageBuffersPerPipelineLayout = 4,
  maxSampledTexturesPerShaderStage = 16, maxSamplersPerShaderStage = 16, maxStorageBuffersPerShaderStage = 8,
  maxStorageTexturesPerShaderStage = 4, maxUniformBuffersPerShaderStage = 12, maxUniformBufferBindingSize = 65536,
  maxStorageBufferBindingSize = 134217728, minUniformBufferOffsetAlignment = 256, minStorageBufferOffsetAlignment = 256,
  maxVertexBuffers = 8, maxBufferSize = 134217728, maxVertexAttributes = 16, maxVertexBufferArrayStride = 2048,
  maxColorAttachments = 8, maxComputeWorkgroupStorageSize = 16384, maxComputeInvocationsPerWorkgroup = 256,
  maxComputeWorkgroupSizeX = 256, maxComputeWorkgroupSizeY = 256, maxComputeWorkgroupSizeZ = 64,
  maxComputeWorkgroupsPerDimension = 65535}
local function set() return R.construct(R.G(global, "Set"), R.G(global, "Set")) end

local listeners = {}
local function uncaptured(message)
  env.log("error", "WebGPU: " .. message)
  local e = obj{type = "uncapturederror", error = obj{message = message}}
  local on = device and get(device, "onuncapturederror")
  if on then R.call(on, device, e) end
  for _, f in ipairs(listeners) do R.call(f, device, e) end
end
proto("device", {
  createBuffer = function(_, desc)
    local size, usage, mapped = get(desc, "size"), get(desc, "usage"), get(desc, "mappedAtCreation")
    if type(size) ~= "number" or type(usage) ~= "number" or size < 0 or size > LIMITS.maxBufferSize then
      R.throw("RangeError", "tamanho de buffer inv\225lido")
    end
    local real = usage
    if real % 4 >= 2 then real = real - 2 if real % 16 < 8 then real = real + 8 end end -- MAP_WRITE e emulado
    local o, i = make("buffer", {size = size, usage = real}, {size = size, usage = usage, mapState = mapped and "mapped" or "unmapped"})
    if mapped then i.map = {offset = 0, size = size, write = true, creation = true} else emitBuffer(i) end
    return o
  end,
  createTexture = function(_, desc)
    local d = conv(desc)
    local o, i = texture({}, d)
    push("texture", i.id, d)
    return o
  end,
  createShaderModule = function(_, desc)
    local o, i = make("shader", {})
    push("shader", i.id, R.bytes.utf8(R.TOS(get(desc, "code"))))
    return o
  end,
  createSampler = shared("sampler", "sampler"),
  createBindGroupLayout = shared("layout", "bgl"),
  createPipelineLayout = shared("pipelinelayout", "pll"),
  createBindGroup = shared("group", "group"),
  createRenderPipeline = pipeline("rpipe"),
  createComputePipeline = pipeline("cpipe"),
  createRenderPipelineAsync = function(this, desc) return promise(pipeline("rpipe")(this, desc)) end,
  createComputePipelineAsync = function(this, desc) return promise(pipeline("cpipe")(this, desc)) end,
  createCommandEncoder = function() return (make("encoder", {ops = {}})) end,
  createRenderBundleEncoder = function() fail("render bundles n\227o s\227o suportados no Nexus") end,
  createQuerySet = function() fail("query sets n\227o s\227o suportados no Nexus") end,
  importExternalTexture = function() fail("v\237deo como textura n\227o \233 suportado") end,
  pushErrorScope = function() open[#open + 1] = true end,
  popErrorScope = function()
    local p, res, rej = R.deferred()
    if not table.remove(open) then rej(R.mkerr("Error", "nenhum error scope")) else scopes[#scopes + 1] = res end
    return p
  end,
  addEventListener = function(_, kind, f) if kind == "uncapturederror" then listeners[#listeners + 1] = f end end,
  removeEventListener = function(_, _, f) for k, v in ipairs(listeners) do if v == f then table.remove(listeners, k) break end end end,
  destroy = function()
    if session then session.close() M.lost("destroyed", "o dispositivo foi destru\237do") end
  end,
})

-- tudo o que dependia da sessao morre junto; a pagina pode pedir outro adaptador
function M.lost(reason, message)
  local lost, r, w, sc = losers, reads, waiting, scopes
  losers, reads, waiting, scopes, open = {}, {}, {}, {}, {}
  session, device, cache, listeners = nil, nil, {}, {}
  canvas = canvas and {node = canvas.node, context = canvas.context}
  surface = G.surface()
  for _, v in ipairs(env.views()) do v.gpu = nil end
  env.redraw()
  if reason ~= "destroyed" then env.log("warn", "WebGPU: " .. message) end
  for _, resolve in ipairs(lost) do resolve(obj{reason = reason == "destroyed" and "destroyed" or "unknown", message = message}) end
  for _, f in pairs(r) do f(nil, message) end
  for _, f in ipairs(w) do f() end
  for _, f in ipairs(sc) do f(NULL) end
end

local function connect(done)
  if session then return done(true) end
  if opening then opening[#opening + 1] = done return end
  local o = {done}
  opening = o
  o.s = G.open(env.api, function(ok, why)
    post(function()
      if opening ~= o then return end
      opening = nil
      if ok then
        session = o.s
        o.s.onlost = function(message) post(function() if session == o.s then M.lost("unknown", message) end end) end
      else env.log("warn", "WebGPU indispon\237vel: " .. tostring(why)) end
      for _, f in ipairs(o) do f(ok) end
    end)
  end)
end

proto("adapter", {
  requestDevice = function(_, desc)
    local p, res, rej = R.deferred()
    local features = get(desc, "requiredFeatures")
    if features and R.G(features, "length") > 0 then
      rej(R.mkerr("TypeError", "o Nexus n\227o oferece extens\245es do WebGPU"))
      return p
    end
    connect(function(ok)
      if not ok then rej(R.mkerr("Error", "a placa n\227o respondeu")) return end
      local d = make("device", {})
      local lost, resolve = R.deferred()
      losers[#losers + 1] = resolve
      for k, v in pairs{lost = lost, features = set(), limits = obj(LIMITS), queue = (make("queue", {})), onuncapturederror = NULL} do
        S(d, k, v)
      end
      device = d
      res(d)
    end)
    return p
  end,
})
local gpu = obj{wgslLanguageFeatures = set()}
hidden(gpu, "requestAdapter", FN(function()
  local p, res = R.deferred()
  connect(function(ok)
    if not ok then res(NULL) return end
    res((make("adapter", {}, {features = set(), limits = obj(LIMITS), isFallbackAdapter = false,
      info = obj{vendor = "", architecture = "", device = session.name, description = session.name}})))
  end)
  return p
end, "requestAdapter", 0))
hidden(gpu, "getPreferredCanvasFormat", FN(function() return "bgra8unorm" end, "getPreferredCanvasFormat", 0))
M.gpu = gpu

for name, values in pairs{
  GPUBufferUsage = {MAP_READ = 1, MAP_WRITE = 2, COPY_SRC = 4, COPY_DST = 8, INDEX = 16, VERTEX = 32, UNIFORM = 64, STORAGE = 128,
    INDIRECT = 256, QUERY_RESOLVE = 512},
  GPUTextureUsage = {COPY_SRC = 1, COPY_DST = 2, TEXTURE_BINDING = 4, STORAGE_BINDING = 8, RENDER_ATTACHMENT = 16},
  GPUShaderStage = {VERTEX = 1, FRAGMENT = 2, COMPUTE = 4},
  GPUMapMode = {READ = 1, WRITE = 2},
  GPUColorWrite = {RED = 1, GREEN = 2, BLUE = 4, ALPHA = 8, ALL = 15},
} do hidden(global, name, obj(values)) end

-- ===== imagens: os bytes do arquivo vao para a placa, que abre =====
local function dimensions(s)
  if s:sub(1, 8) == "\137PNG\r\n\26\n" then
    local function n(p) local a, b, c, d = byte(s, p, p + 3) return a * 16777216 + b * 65536 + c * 256 + d end
    return n(17), n(21)
  elseif s:sub(1, 4) == "GIF8" then
    local a, b, c, d = byte(s, 7, 10)
    return a + b * 256, c + d * 256
  elseif s:sub(1, 2) == "\255\216" then
    local p = 3
    while p + 8 <= #s do
      local ff, marker, a, b = byte(s, p, p + 3)
      if ff ~= 255 then return end
      if marker >= 192 and marker <= 207 and marker ~= 196 and marker ~= 200 and marker ~= 204 then
        local h1, h2, w1, w2 = byte(s, p + 5, p + 8)
        return w1 * 256 + w2, h1 * 256 + h2
      end
      p = p + 2 + a * 256 + b
    end
  end
end
hidden(global, "createImageBitmap", FN(function(_, source)
  local p, res, rej = R.deferred()
  local blob = get(source, "b") -- Blob de webapi.lua: os bytes como o fetch entregou
  local data = type(blob) == "string" and (env.raw(blob) or blob)
  local w, h
  if data then w, h = dimensions(data) end
  if not w then rej(R.mkerr("Error", "createImageBitmap: s\243 PNG, JPEG ou GIF vindos de um Blob")) return p end
  local o = make("image", {data = data}, {width = w, height = h})
  hidden(o, "close", FN(function() end, "close", 0))
  res(o)
  return p
end, "createImageBitmap", 1))

-- ===== o <canvas> =====
local function side(n, k, fallback) return tonumber((n.attrs[k] or ""):match("^%d+")) or fallback end
local function context(n)
  local c
  local ctx = obj{canvas = D.wrap(n)}
  local function method(name, f) hidden(ctx, name, FN(f, name, 1)) end
  method("configure", function(_, desc)
    info(get(desc, "device"), "device")
    canvas = canvas and canvas.node == n and canvas or {node = n, context = ctx}
    canvas.format = R.TOS(get(desc, "format"))
    canvas.usage = get(desc, "usage") or 16
  end)
  method("unconfigure", function() if canvas and canvas.node == n then canvas.format = nil end end)
  method("getCurrentTexture", function()
    c = canvas
    if not (c and c.node == n and c.format and session) then fail("o canvas n\227o foi configurado") end
    local w, h = max(1, side(n, "width", 300)), max(1, side(n, "height", 150))
    if not c.texture or c.w ~= w or c.h ~= h then
      if c.texture then release(c.texture) end
      local o, i = texture({}, {size = {w, h}, format = c.format, usage = c.usage})
      push("canvas", i.id, w, h, c.format, c.usage)
      c.texture, c.w, c.h, c.id = o, w, h, i.id
    end
    return c.texture
  end)
  return ctx
end
local contexts = setmetatable({}, {__mode = "k"})
local function ext(name, f)
  local old = D.ext[name]
  D.ext[name] = function(n, doc) if n.tag == "canvas" then return f(n) end if old then return old(n, doc) end end
end
ext("width", function(n) return side(n, "width", 300) end)
ext("height", function(n) return side(n, "height", 150) end)
local function laid(n, k, fallback)
  local pg = env.page()
  local b = pg and env.boxes(pg)[n]
  return b and floor(b[k] + 0.5) or fallback
end
ext("clientWidth", function(n) return laid(n, 3, side(n, "width", 300)) end)
ext("clientHeight", function(n) return laid(n, 4, side(n, "height", 150)) end)
ext("getContext", function(n)
  return FN(function(_, kind)
    if kind ~= "webgpu" then return NULL end
    contexts[n] = contexts[n] or context(n)
    return contexts[n]
  end, "getContext", 1)
end)
D.set = function(n, k, v)
  if n.tag ~= "canvas" or k ~= "width" and k ~= "height" then return false end
  local value = tostring(max(0, floor(R.TN(v))))
  if n.attrs[k] ~= value then n.attrs[k] = value env.changed() end
  return true
end

-- ===== quadros =====
hidden(global, "requestAnimationFrame", FN(function(_, f)
  rafId = rafId + 1
  rafs[#rafs + 1] = {rafId, f}
  return rafId
end, "requestAnimationFrame", 1))
hidden(global, "cancelAnimationFrame", FN(function(_, id)
  for k, r in ipairs(rafs) do if r[1] == id then table.remove(rafs, k) break end end
end, "cancelAnimationFrame", 1))
local started = now()

-- onde o canvas cai numa tela, em letras: x, y (ja rolado), largura, altura
local function place(v, pg)
  local b = canvas and canvas.format and env.boxes(pg)[canvas.node]
  if not b then return end
  local z = pg.zoom
  local x = max(0, floor((v.w - pg.w) / 2)) + floor(b[1] * z / 8) + 1
  local y = floor(b[2] * z / 12) - v.scroll + 2
  local w, h = min(164, floor(b[3] * z / 8 + 0.5)), min(81, floor(b[4] * z / 12 + 0.5))
  if w < 1 or h < 1 or y > v.h - 1 or y + h - 1 < 2 then return end
  return x, y, w, h
end
local function sizes()
  local out, seen = {}, {}
  for _, v in ipairs(env.views()) do
    local _, _, w, h
    if v.page then _, _, w, h = place(v, v.page) end
    if w and not seen[w .. "x" .. h] and #out < 3 then
      seen[w .. "x" .. h] = true
      out[#out + 1] = {w = w, h = h}
    end
  end
  return out
end
-- as linhas "rows" (ou todas) do quadro nesta tela
local function paintView(v, pg, rows)
  local x, y, w, h = place(v, pg)
  if not x then return end
  for i, s in ipairs(surface.sizes) do
    if s.w == w and s.h == h then
      for r = 1, h do
        local at = y + r - 1
        if at >= 2 and at <= v.h - 1 and (not rows or rows[i] and rows[i][r]) then
          local row = surface.rows[i][r]
          local n = min(w, v.w - x + 1)
          if n > 0 then
            v.t.setCursorPos(x, at)
            v.t.blit(row[1]:sub(1, n), row[2]:sub(1, n), row[3]:sub(1, n))
          end
        end
      end
    end
  end
end
function M.draw(v, pg) if surface.palette then paintView(v, pg) end end

local HEX = "0123456789abcdef"
local function rgb(c) return floor(c / 65536), floor(c / 256) % 256, c % 256 end
-- com o canvas na tela valem as 16 cores do quadro; o resto da pagina vai para as mais parecidas.
-- devolve o mapa de letra de cor antiga -> nova, ou nil (cores da pagina)
function M.palette(v, pg, strip)
  local pal = surface.palette
  if not (pal and strip and place(v, pg)) then
    if v.gpu then v.gpu = nil env.colors(v, strip) v.repaint = true end
    return
  end
  if v.gpu and v.gpu.pal == pal and v.gpu.strip == strip then
    v.dark, v.light = v.gpu.dark, v.gpu.light
    return v.gpu.map
  end
  env.colors(v, strip) -- v.dark e v.light de novo nas cores da pagina
  for i = 0, 15 do v.t.setPaletteColour(2 ^ i, byte(pal, i * 3 + 1) * 65536 + byte(pal, i * 3 + 2) * 256 + byte(pal, i * 3 + 3)) end
  local map = {}
  for i = 1, 16 do
    local r, g, b = rgb(strip.pal[i] or 0)
    local best, near = 1e9, 0
    for c = 0, 15 do
      local x, y, z = byte(pal, c * 3 + 1, c * 3 + 3)
      local d = 3 * (x - r) ^ 2 + 6 * (y - g) ^ 2 + (z - b) ^ 2
      if d < best then best, near = d, c end
    end
    map[HEX:sub(i, i)] = HEX:sub(near + 1, near + 1)
  end
  v.gpu = {pal = pal, strip = strip, map = map, dark = map[v.dark] or v.dark, light = map[v.light] or v.light}
  v.dark, v.light, v.repaint = v.gpu.dark, v.gpu.light, true
  return map
end
-- as cores que o quadro tem de guardar para o resto da pagina: a mais escura e a mais clara
local function pageColors()
  local pg = env.page()
  local pal = pg and pg.strip and pg.strip.pal
  if not pal or #pal == 0 then return "" end
  local dark, light
  for _, c in ipairs(pal) do
    local r, g, b = rgb(c)
    local l = 3 * r + 6 * g + b
    if not dark or l < dark[1] then dark = {l, c} end
    if not light or l > light[1] then light = {l, c} end
  end
  return ("&p=%06x,%06x"):format(dark[2], light[2])
end

local function reply(answer)
  local r, w, s = reads, waiting, scopes
  reads, waiting, scopes = {}, {}, {}
  local changed, palette = surface.apply(answer.frame)
  if palette then env.redraw()
  elseif next(changed) then
    for _, v in ipairs(env.views()) do if v.page then pcall(paintView, v, v.page, changed) end end
  end
  post(function()
    for id, f in pairs(r) do f(answer.reads[id], answer.errors[1] or "a leitura falhou") end
    for k, message in ipairs(answer.errors) do
      if k == 1 and s[1] then table.remove(s, 1)(obj{message = R.latin1(message)}) else uncaptured(R.latin1(message)) end
    end
    for _, f in ipairs(s) do f(NULL) end
    for _, f in ipairs(w) do f() end
  end)
end
local function send()
  local query, shape = "", {}
  if canvas and canvas.id and canvas.format then
    shape = sizes()
    if #shape > 0 then
      surface.resize(shape)
      local names = {}
      for i, s in ipairs(shape) do names[i] = s.w .. "x" .. s.h end
      query = "&c=" .. canvas.id .. "&s=" .. concat(names, ",") .. (surface.fresh and "&f=1" or "") .. pageColors()
    end
  end
  if #session.cmds == 0 and query == "" then return end
  if canvas and query ~= "" then canvas.drawn = false end
  sent = now()
  local s = session
  s.flush(query, function(answer, why)
    if session ~= s then return end
    if not answer then post(function() if session == s then M.lost("unknown", why) end end) return end
    local ok, err = pcall(reply, answer)
    if not ok then env.log("error", tostring(err)) end
  end)
end
-- a tela mostra o canvas num tamanho que ainda nao pedimos (rolou, mudou o zoom, outra tela)
local function stale()
  if not (canvas and canvas.id) then return false end
  local shape = sizes()
  if #shape == 0 then return false end
  if #shape ~= #surface.sizes then return true end
  for i, s in ipairs(shape) do if surface.sizes[i].w ~= s.w or surface.sizes[i].h ~= s.h then return true end end
  return false
end
-- chamada depois de cada rodada de scripts: manda o que se acumulou e marca o proximo quadro
function M.pump()
  if running then return end
  if session and not session.busy() and (#session.cmds > 0 or canvas and canvas.drawn or stale()) then send() end
  if #rafs > 0 and not rafTimer and not (session and session.busy()) then
    rafTimer = os.startTimer(max(0, FRAME - (now() - sent)) / 1000)
  end
end
local function frame()
  if session and session.busy() then return end
  local due = rafs
  rafs = {}
  sent = now()
  running = true
  for _, r in ipairs(due) do
    local ok, err = pcall(R.call, r[2], nil, now() - started)
    if not ok then
      local thrown = R.catchable(err) and R.TOS(R.CATCH(err)) or nil
      if not thrown then running = false error(err, 0) end
      env.log("error", thrown)
    end
    R.jobs()
  end
  running = false
  if session and (#session.cmds > 0 or canvas and canvas.drawn) then send() end
end

-- ===== entrada =====
local NAMED = {up = {"ArrowUp", "ArrowUp", 38}, down = {"ArrowDown", "ArrowDown", 40}, left = {"ArrowLeft", "ArrowLeft", 37},
  right = {"ArrowRight", "ArrowRight", 39}, space = {" ", "Space", 32}, enter = {"Enter", "Enter", 13}, tab = {"Tab", "Tab", 9},
  backspace = {"Backspace", "Backspace", 8}, leftShift = {"Shift", "ShiftLeft", 16}, rightShift = {"Shift", "ShiftRight", 16},
  leftCtrl = {"Control", "ControlLeft", 17}, rightCtrl = {"Control", "ControlRight", 17}, leftAlt = {"Alt", "AltLeft", 18}}
for i, name in ipairs{"one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "zero"} do
  NAMED[name] = {tostring(i % 10), "Digit" .. i % 10, 48 + i % 10}
end
local taps = {}
local function fire(n, type_, fields)
  local init = {bubbles = true, cancelable = true}
  for k, v in pairs(fields) do init[k] = v end
  D.fire(n, type_, init)
end
-- teclas e toque na pagina com canvas; true: era dela
function M.input(e)
  if not (canvas and canvas.format) then return false end
  if e[1] == "char" then return true end
  if e[1] ~= "key" and e[1] ~= "key_up" then return false end
  local name = keys.getName(e[2])
  if not name or name:find("^f%d") then return false end
  local k = NAMED[name] or #name == 1 and {name, "Key" .. name:upper(), byte(name:upper())}
  if not k then return false end
  local type_, again = e[1] == "key" and "keydown" or "keyup", e[1] == "key" and e[3] or false
  local n = canvas.node
  post(function()
    fire(env.target() or n, type_, {key = k[1], code = k[2], keyCode = k[3], which = k[3], ["repeat"] = again})
  end)
  return true
end
-- toque na tela v: x, y em letras dela
function M.click(v, x, y)
  local pg = v.page
  local cx, cy, w, h = place(v, pg)
  if not cx or x < cx or x >= cx + w or y < cy or y >= cy + h then return false end
  local n = canvas.node
  local b = env.boxes(pg)[n]
  -- o meio da letra, na mesma proporcao dentro da caixa (CSS px)
  local ox, oy = (x - cx + 0.5) / w * b[3], (y - cy + 0.5) / h * b[4]
  local top = b[2] + oy
  local at = {clientX = b[1] + ox, clientY = top - v.scroll * 12 / pg.zoom, pageX = b[1] + ox, pageY = top, offsetX = ox, offsetY = oy,
    button = 0, buttons = 1, pointerId = 1, pointerType = "mouse", isPrimary = true}
  post(function() fire(n, "pointerdown", at) fire(n, "mousedown", at) end)
  taps[os.startTimer(0.15)] = function()
    post(function()
      at.buttons = 0
      fire(n, "pointerup", at) fire(n, "mouseup", at) fire(n, "click", at)
    end)
  end
  return true
end

function M.event(e)
  if e[1] == "timer" and e[2] == rafTimer then
    rafTimer = nil
    post(frame)
    return true
  end
  if e[1] == "timer" and taps[e[2]] then
    local f = taps[e[2]]
    taps[e[2]] = nil
    f()
    return true
  end
  local s = session or opening and opening.s
  return s and s.event(e) or false
end
function M.stop()
  if session then session.close() end
  if opening and opening.s then opening.s.close() end
  session, opening, canvas, rafs = nil, nil, nil, {}
  surface = G.surface()
  for _, v in ipairs(env.views()) do v.gpu = nil end
end

return M
end
