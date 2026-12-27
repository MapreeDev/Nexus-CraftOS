-- régua de layout: caixas do motor x caixas do Chrome (expected.json)
-- uso, na raiz do repositório: luajit test/box/run.lua [caso]
dofile("test/env.lua")
colors = {}
local d = os.getenv("ENG") or "src/nexus/engine"
local E = assert(loadfile(d .. "/init.lua"))(d)
local TOL = {4, 6, 4, 6} -- meia célula em x, y, w, h

local function read(path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a")
  f:close()
  return s
end

-- mesmo deslocamento que o paint.lua aplica (relative, inset e translate não mudam o fragmento)
local function shift(s, f)
  local function val(v, base) if type(v) == "function" then return v(base) end return type(v) == "number" and v or 0 end
  local dx, dy = val(s.tx, f.w), val(s.ty, f.h)
  if s.pos == "relative" then
    if s.left and s.left ~= "auto" then dx = dx + val(s.left, 0) elseif s.right and s.right ~= "auto" then dx = dx - val(s.right, 0) end
    if s.top and s.top ~= "auto" then dy = dy + val(s.top, 0) elseif s.bottom and s.bottom ~= "auto" then dy = dy - val(s.bottom, 0) end
  end
  return dx, dy
end

-- id -> {x, y, w, h} na página, a partir da árvore de fragmentos
local function collect(f, x, y, out)
  local dx, dy = shift(f.b.s, f)
  x, y = x + dx, y + dy
  local id = f.b.n and f.b.n.attrs.id
  if id and not out[id] then out[id] = {x, y, f.w, f.h} end
  for _, k in ipairs(f.kids) do collect(k.f, x + k.x, y + k.y, out) end
  return out
end

local function boxes(name)
  local p = E.parse{html = read("test/box/cases/" .. name .. ".html"), entities = function(s) return s end, load = function() return {} end}
  return collect(E.render(p, {cols = 100, rows = 38}).fr, 0, 0, {})
end

local function show(b) return ("%g,%g %gx%g"):format(unpack(b)) end

local function check(name, want)
  local ok, got = pcall(boxes, name)
  if not ok then return {"erro do motor: " .. tostring(got)}, 0 end
  local ids, bad, good = {}, {}, 0
  for id in pairs(want) do ids[#ids + 1] = id end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local w, g = want[id], got[id]
    local same = g ~= nil
    for i = 1, 4 do same = same and math.abs(g[i] - w[i]) <= TOL[i] end
    if same then good = good + 1
    else bad[#bad + 1] = ("#%s esperado %s obtido %s"):format(id, show(w), g and show(g) or "sem caixa") end
  end
  return bad, good
end

local n, m, nb, mb = 0, 0, 0, 0
for line in read("test/box/expected.json"):gmatch("[^\n]+") do
  local name, body = line:match('^"([^"]+)": {(.*)},?$')
  if name and (not arg[1] or arg[1] == name) then
    local want, total = {}, 0
    for id, list in body:gmatch('"([^"]+)": %[([^%]]*)%]') do
      local v = {}
      for num in list:gmatch("[^, ]+") do v[#v + 1] = tonumber(num) end
      want[id], total = v, total + 1
    end
    local bad, good = check(name, want)
    m, mb, nb = m + 1, mb + total, nb + good
    if #bad == 0 then n = n + 1 print("ok  " .. name)
    else print("XX  " .. name .. ": " .. table.concat(bad, "; ")) end
  end
end
if m == 0 then io.stderr:write("caso não encontrado em expected.json: " .. tostring(arg[1]) .. "\n") os.exit(2) end
print(("BOX %d/%d  (caixas %d/%d)"):format(n, m, nb, mb))
os.exit(n == m and 0 or 1)
