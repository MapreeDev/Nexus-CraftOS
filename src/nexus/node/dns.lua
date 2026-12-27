-- ponte do DNS da rede do jogo (names.lua) para o modulo "dns" e o require('craftos').dns:
-- native.dns(operacao, a, b, cb(codigo ou null, valor ou motivo))
return function(R, net, host)
local NULL, obj = R.NULL, host.obj

local function info(name, id, port, up)
  return obj{name = name .. ".local", id = id, port = port, host = "pc" .. id, up = up}
end

local OPS = {
  lookup = function(dns, done, name)
    dns.resolve(name, function(id, port)
      if id then done(nil, info(dns.label(name), id, port))
      else done("ENOTFOUND", "o nome " .. name .. " nao existe na rede do jogo") end
    end)
  end,
  register = function(dns, done, name, port)
    dns.register(name, port, function(code, why)
      if code then done(code, why) else done(nil, dns.label(name) .. ".local") end
    end)
  end,
  unregister = function(dns, done, name)
    local code, why = dns.unregister(name)
    host.later(function() done(code, why) end)
  end,
  list = function(dns, done)
    dns.list(function(rows)
      local out = {}
      for i, r in ipairs(rows) do out[i] = info(r.name, r.id, r.port, r.up) end
      done(nil, host.arr(out))
    end)
  end,
}

return function(op, a, b, cb)
  local dns = net.names()
  if op == "down" then return dns.down(a) end
  host.hold(1)
  OPS[op](dns, function(code, value)
    host.hold(-1)
    host.call(cb, code or NULL, value)
  end, a, b)
end
end
