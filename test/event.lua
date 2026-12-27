-- como o CC: Tweaked: os.queueEvent copia as tabelas e perde as funcoes no caminho
local function plain(v)
  if type(v) == "function" or type(v) == "thread" or type(v) == "userdata" then return nil end
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do k = plain(k) if k ~= nil then out[k] = plain(x) end end
  return out
end
return function(...)
  local out = {n = select("#", ...)}
  for i = 1, out.n do out[i] = plain((select(i, ...))) end
  return (table.unpack or unpack)(out, 1, out.n)
end
