-- gpu: a placa de vídeo do relay (WebGPU). Nada aqui espera: quem chama passa os eventos a s.event(e).
--   local G = assert(loadfile("/nexus/gpu.lua", nil, _ENV))()
--   local s = G.open(nexus_gpu, function(ok, por_que) end)
--   s.push(G.list("buffer", id, {size = 16, usage = 8}))     -- comandos (ver GpuHost.java)
--   s.flush("&c=1&s=80x30", function(resposta, por_que) end) -- resposta = {errors=, reads=, frame=}; nil: a placa caiu
-- Sem placa (sem configuração, fora do ar, ocupada) open avisa logo e nada quebra.
local floor, byte, char, format, concat = math.floor, string.byte, string.char, string.format, table.concat
local DIR = NEXUS_DIR or "/nexus"
local tunnel = assert(loadfile(DIR .. "/tunnel.lua", nil, _ENV))()
local paint = assert(loadfile(DIR .. "/screen.lua", nil, _ENV))()

local M = {}
local REF, BYTES, LIST = {}, {}, {}
function M.ref(id) return setmetatable({id}, REF) end
function M.bytes(s) return setmetatable({s}, BYTES) end
-- lista que pode ter buracos (nil) ou estar vazia
function M.list(...) return setmetatable({n = select("#", ...), ...}, LIST) end
function M.array(t, n) t.n = n return setmetatable(t, LIST) end

local function u32(n) return char(n % 256, floor(n / 256) % 256, floor(n / 65536) % 256, floor(n / 16777216) % 256) end
local function encode(v, out)
  local t = type(v)
  if v == nil then out[#out + 1] = "n"
  elseif t == "boolean" then out[#out + 1] = v and "t" or "f"
  elseif t == "number" then
    -- Java spells the non finite ones differently from Lua
    local text = v ~= v and "NaN" or v == 1 / 0 and "Infinity" or v == -1 / 0 and "-Infinity" or format("%.17g", v)
    out[#out + 1] = "d" .. text .. "\0"
  elseif t == "string" then out[#out + 1] = "s" .. u32(#v) out[#out + 1] = v
  else
    local mt = getmetatable(v)
    if mt == REF then out[#out + 1] = "r" .. u32(v[1])
    elseif mt == BYTES then out[#out + 1] = "b" .. u32(#v[1]) out[#out + 1] = v[1]
    elseif mt == LIST or v[1] ~= nil then
      local n = mt == LIST and v.n or #v
      out[#out + 1] = "a" .. u32(n)
      for i = 1, n do encode(v[i], out) end
    else
      local keys = {}
      for k in pairs(v) do keys[#keys + 1] = k end
      table.sort(keys) -- o mesmo descritor dá sempre os mesmos bytes
      out[#out + 1] = "m" .. u32(#keys)
      for _, k in ipairs(keys) do
        out[#out + 1] = char(#k) .. k
        encode(v[k], out)
      end
    end
  end
end
function M.encode(v)
  local out = {}
  encode(v, out)
  return concat(out)
end
local function int(s, p)
  local a, b, c, d = byte(s, p, p + 3)
  return a + b * 256 + c * 65536 + d * 16777216
end
function M.decode(s)
  local p = 1
  local function read()
    local tag = s:sub(p, p)
    p = p + 1
    if tag == "n" then return nil elseif tag == "t" then return true elseif tag == "f" then return false
    elseif tag == "d" then
      local z = s:find("\0", p, true)
      local v = tonumber(s:sub(p, z - 1))
      p = z + 1
      return v
    elseif tag == "r" then p = p + 4 return int(s, p - 4)
    elseif tag == "s" or tag == "b" then
      local n = int(s, p)
      p = p + 4 + n
      return s:sub(p - n, p - 1)
    end
    local n = int(s, p)
    p = p + 4
    local v = {}
    if tag == "a" then
      for i = 1, n do v[i] = read() end
    else
      assert(tag == "m", "resposta inválida da placa")
      for _ = 1, n do
        local len = byte(s, p)
        local k = s:sub(p + 1, p + len)
        p = p + 1 + len
        v[k] = read()
      end
    end
    return v
  end
  return read()
end

local OPEN_WAIT, BATCH_WAIT, FORGET = 2.5, 15, 10000
local none, reason = 0, nil -- "sem placa" vale por alguns segundos, sem perguntar de novo

local function latin(s)
  return (tostring(s):gsub("\195([\128-\191])", function(c) return char(c:byte() + 64) end))
end

function M.open(api, done)
  local s = {cmds = {}, state = "opening"}
  local waiting, timer, relay = {}, nil, nil
  local function refuse(why)
    s.state, none, reason = "dead", os.epoch("utc") + FORGET, why
    done(nil, why)
  end
  local function ask(kind, path, body)
    local ok, mark = pcall(relay.send, "/gpu/" .. path, body)
    if ok then waiting[mark] = kind end
    return ok
  end
  -- acabou: quem espera um lote fica sabendo
  local function lose(why)
    local cb = s.pending
    s.state, s.pending = "dead", nil
    if cb then cb(nil, why) elseif s.onlost then s.onlost(why) end
  end

  function s.push(command) s.cmds[#s.cmds + 1] = command end
  function s.busy() return s.pending ~= nil end
  function s.flush(query, cb)
    if s.state ~= "open" or s.pending then return false end
    local body = M.encode(M.array(s.cmds, #s.cmds))
    s.cmds, s.pending = {}, cb
    if not ask("batch", "b?k=" .. s.key .. query, body) then lose("o relay não respondeu") return false end
    timer = os.startTimer(BATCH_WAIT)
    return true
  end
  function s.close()
    if s.state == "open" then ask("close", "close?k=" .. s.key, "") end
    s.state, s.pending = "dead", nil
  end
  function s.event(e)
    if e[1] == "timer" then
      if e[2] ~= timer then return false end
      timer = nil
      if s.state == "opening" then refuse("a placa não respondeu")
      elseif s.pending then lose("a placa não respondeu") end
      return true
    end
    if not relay then return false end
    local mark, status, body = relay.read(e, waiting)
    if not mark then return false end
    local kind = waiting[mark]
    waiting[mark] = nil
    if kind == "open" then
      timer = nil
      local key, name = tostring(body):match("^(%x+) (.*)$")
      if s.state ~= "opening" then -- chegou depois da desistência: fecha
        if status == 200 and key then ask("close", "close?k=" .. key, "") end
      elseif status == 200 and key then
        s.key, s.name, s.state = key, latin(name), "open"
        done(true)
      else refuse(status and body ~= "" and latin(body) or "o relay não respondeu") end
    elseif kind == "batch" and s.pending then
      timer = nil
      local ok, reply = pcall(function()
        assert(status == 200, status and latin(body) or "o relay não respondeu")
        local n = int(body, 1)
        local head = M.decode(body:sub(5, 4 + n))
        local reads = {}
        for _, r in ipairs(head.reads) do reads[r[1]] = r[2] end
        return {errors = head.errors, reads = reads, frame = body:sub(5 + n)}
      end)
      if ok then
        local cb = s.pending
        s.pending = nil
        cb(reply)
      else lose((tostring(reply):gsub("^.-:%d+: ", ""))) end
    end
    return true
  end

  if os.epoch("utc") < none then
    s.state = "dead"
    done(nil, reason)
    return s
  end
  -- so pelo mod ou por nexus.tv: procurar o endereço padrão travaria a página por segundos
  relay = (api or settings.get("nexus.tv")) and tunnel.find("gpu", api)
  if not relay or not ask("open", "open", "") then refuse("WebGPU precisa do nexus-relay com placa de vídeo")
  else timer = os.startTimer(OPEN_WAIT) end
  return s
end

-- o quadro da placa em cada tamanho pedido: surface.rows[i][y] = {texto, frente, fundo}
function M.surface()
  local f = {sizes = {}, rows = {}, palette = nil}
  function f.resize(sizes)
    local same = #sizes == #f.sizes
    for i, s in ipairs(sizes) do same = same and f.sizes[i].w == s.w and f.sizes[i].h == s.h end
    if same then return false end
    f.sizes, f.rows, f.fresh = sizes, {}, true
    for i, s in ipairs(sizes) do
      local rows = {}
      for y = 1, s.h do rows[y] = {(" "):rep(s.w), ("0"):rep(s.w), ("f"):rep(s.w)} end
      f.rows[i] = rows
    end
    return true
  end
  -- devolve as linhas que mudaram por tamanho ({[i] = {[y] = true}}) e se a paleta mudou
  function f.apply(frame)
    if #frame == 0 then return {}, false end
    local changed, palette = {}, false
    local p = paint(frame, 1, f.sizes, function(_, rgb)
      if rgb ~= f.palette then f.palette, palette = rgb, true end
    end, function(i, x, y, text, fg, bg)
      local row = f.rows[i][y + 1]
      for k, part in ipairs{text, fg, bg} do row[k] = row[k]:sub(1, x) .. part .. row[k]:sub(x + #part + 1) end
      changed[i] = changed[i] or {}
      changed[i][y + 1] = true
    end)
    assert(p == #frame + 1, "resposta inválida do relay")
    f.fresh = false
    return changed, palette
  end
  return f
end

return M
