-- DNS da rede do jogo: nome.local -> computador e porta; net.lua carrega so quando um nome aparece.
-- Com o nexus-relay como mod (global nexus_dns) o registro e um so, no servidor, e o numero do computador
-- vem do jogo. Sem o mod, pergunta-se na rede (rednet, protocolo "nxdns") e quem hospeda responde:
-- nesse modo o nome pode ser forjado. Nada de funcao passa por evento (o CC as perde).
local online = ...
local env = _ENV or getfenv()
local os = os
local M = {TTL = 10, WAIT = 0.6}
local PROTO, MAXNAMES = "nxdns", 32
local api = nexus_dns

local G = env._G or _G
G.__nexus_names = G.__nexus_names or {} -- sem o mod: nomes dos programas deste computador, nome -> porta
G.__nexus_known = G.__nexus_known or {} -- sem o mod: a quem cada nome levou, para as disputas
local shared, known = G.__nexus_names, G.__nexus_known
local mine = {} -- registrados por este programa: nome -> porta
local cache, warnings, asking, waiting = {}, {}, {}, {}
local serial = 0

local function int(v, a, b) return type(v) == "number" and v % 1 == 0 and v >= a and v <= b end
-- "Zap.local" -> "zap"; nil se nao pode ser nome
function M.label(name)
  local s = tostring(name):lower():gsub("%.local$", "")
  if #s <= 32 and s:match("^[a-z0-9-]+$") and not s:match("^pc%d+$") and s ~= "localhost" then return s end
end

local function newId()
  serial = serial + 1
  return os.getComputerID() .. "-" .. os.epoch("utc") .. "-" .. serial .. "-" .. math.random(1000000000)
end
-- f roda numa volta seguinte do laco de eventos, como uma resposta da rede
local function later(f)
  local id = newId()
  waiting[id] = f
  os.queueEvent("nexus_dns", id)
end

local function row(name, id, port, up) return {name = name, id = id, port = port, up = up} end

-- quem responde pelo nome (nil: todos); cb(lista de {name, id, port, up})
local function query(label, cb)
  if api then
    return later(function()
      if not label then return cb(api.list()) end
      cb{(api.lookup(label))}
    end)
  end
  local me, here = os.getComputerID(), {}
  for name, port in pairs(shared) do
    if not label or name == label then here[#here + 1] = row(name, me, port, true) end
  end
  if (label and here[1]) or not online() then return later(function() cb(here) end) end
  local id = newId()
  asking[id] = {label = label, got = here, cb = cb, timer = os.startTimer(M.WAIT)}
  rednet.broadcast({v = 1, t = "q", id = id, name = label}, PROTO)
end

-- um dono por nome: o ja conhecido, se respondeu; o usuario e avisado da disputa e da troca
local function choose(name, rows)
  if api then return rows[1] end
  local pick, disputed = rows[1], false
  for _, r in ipairs(rows) do
    if r.id == known[name] then pick = r end
    disputed = disputed or r.id ~= rows[1].id
  end
  local full, old = name .. ".local", warnings[name] -- os avisos cabem na barra de estado
  if disputed then warnings[name] = full .. " em disputa: usando pc" .. pick.id
  elseif known[name] and known[name] ~= pick.id then warnings[name] = full .. " agora \233 pc" .. pick.id .. " (era pc" .. known[name] .. ")"
  else warnings[name] = nil end
  if M.onwarn and warnings[name] and warnings[name] ~= old then M.onwarn(warnings[name]) end
  known[name] = pick.id
  return pick
end

-- cb(id, porta, veioDoCache) ou cb(nil)
function M.resolve(name, cb)
  local label = M.label(name)
  if not label then return later(function() cb() end) end
  local c = cache[label]
  if c and os.epoch("utc") < c.expires then return later(function() cb(c.id, c.port, true) end) end
  query(label, function(rows)
    if not rows[1] then return cb() end
    local r = choose(label, rows)
    cache[label] = {id = r.id, port = r.port, expires = os.epoch("utc") + M.TTL * 1000}
    cb(r.id, r.port)
  end)
end
function M.forget(name) cache[M.label(name) or ""] = nil end
function M.warning(name) return warnings[M.label(name) or ""] end

-- cb(lista ordenada de {name, id, port, up}), um dono por nome
function M.list(cb)
  query(nil, function(rows)
    local by, names, out = {}, {}, {}
    for _, r in ipairs(rows) do
      if not by[r.name] then by[r.name], names[#names + 1] = {}, r.name end
      table.insert(by[r.name], r)
    end
    table.sort(names)
    for i, name in ipairs(names) do out[i] = choose(name, by[name]) end
    cb(out)
  end)
end

-- pagina local/rede do navegador: os sites no ar
function M.page(rows)
  local out = {"<title>Rede</title><h1>Sites da rede</h1>"}
  for _, r in ipairs(rows) do
    if r.up then
      out[#out + 1] = ('<p><a href="http://%s.local/">%s.local</a> pc%d, porta %d</p>'):format(r.name, r.name, r.id, r.port)
    end
  end
  if not out[2] then out[2] = "<p>Nenhum site .local no ar agora.</p>" end
  return table.concat(out)
end

---------------------------------------------------------------- posse
local INVALID = "nome (a-z, 0-9 e -, at\233 32; pcN e localhost s\227o reservados) ou porta inv\225lidos"
local OTHER = "o nome j\225 \233 de outro computador"

-- cb() ou cb(codigo, motivo), sempre depois
function M.register(name, port, cb)
  local label = M.label(name)
  if not (label and int(port, 1, 65535)) then return later(function() cb("EINVAL", INVALID) end) end
  if api then
    return later(function()
      local ok, code, why = api.register(label, port)
      if not ok then return cb(code, why) end
      mine[label], cache[label] = port, nil
      cb()
    end)
  end
  local function keep()
    mine[label], shared[label], cache[label] = port, port, nil
    online() -- para ouvir as perguntas
    cb()
  end
  if shared[label] then return later(keep) end -- outro programa deste computador
  query(label, function(rows)
    if rows[1] then return cb("EEXIST", OTHER) end
    keep()
  end)
end

local function down(label)
  mine[label] = nil
  if api then api.down(label) else shared[label] = nil end
end
-- o servidor da porta fechou, ou o programa saiu: a posse fica, so sai do ar
function M.down(port)
  for label, p in pairs(mine) do if p == port then down(label) end end
end
function M.stop()
  for label in pairs(mine) do down(label) end
end

-- o dono solta o nome; devolve nada, ou codigo e motivo
function M.unregister(name)
  local label = M.label(name)
  if not label then return "EINVAL", INVALID end
  if api then
    local ok, code, why = api.unregister(label)
    if not ok then return code, why end
  elseif not shared[label] then return "ENOTFOUND", "o nome n\227o existe"
  else shared[label] = nil end
  mine[label], cache[label] = nil, nil
end

---------------------------------------------------------------- eventos
local function answer(from, m)
  local found = {}
  for name, port in pairs(mine) do
    if (m.name == nil or m.name == name) and #found < MAXNAMES then found[#found + 1] = {name = name, port = port} end
  end
  if found[1] then rednet.send(from, {v = 1, t = "a", id = m.id, names = found}, PROTO) end
end
-- resposta da rede: nada e confiavel; o computador e o remetente, nunca o que a mensagem diz
local function heard(from, m)
  local q = asking[m.id]
  if not q or type(m.names) ~= "table" then return end
  for i = 1, MAXNAMES do
    local r = m.names[i]
    if type(r) ~= "table" then break end
    if type(r.name) == "string" and M.label(r.name) == r.name and (not q.label or r.name == q.label) and int(r.port, 1, 65535) then
      q.got[#q.got + 1] = row(r.name, from, r.port, true)
    end
  end
end

-- verdadeiro se o evento era do DNS
function M.event(e)
  if e[1] == "nexus_dns" then
    local f = waiting[e[2]]
    if not f then return false end
    waiting[e[2]] = nil
    f()
    return true
  elseif e[1] == "timer" then
    for id, q in pairs(asking) do
      if q.timer == e[2] then
        asking[id] = nil
        q.cb(q.got)
        return true
      end
    end
  elseif e[1] == "rednet_message" and e[4] == PROTO then
    local m = e[3]
    if type(m) == "table" and m.v == 1 and type(m.id) == "string" and #m.id <= 64 then
      if m.t == "q" then answer(e[2], m) elseif m.t == "a" then heard(e[2], m) end
    end
    return true
  end
  return false
end

return M
