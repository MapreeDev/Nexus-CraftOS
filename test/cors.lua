-- pedidos de script: cookies, redirecionamentos, CORS e preflight, sem navegador
dofile("test/env.lua")
os.epoch = function() return os.time() * 1000 end
local data = assert(loadfile("src/nexus/sitedata.lua"))()
local W = dofile("src/nexus/webnet.lua")
local fetch = assert(loadfile("src/nexus/fetch.lua"))(data, W.resolve, {["User-Agent"] = "nexus"})
local fails = 0
local function eq(a, b, m) if a ~= b then fails = fails + 1 print("FALHOU " .. m .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end end
local PAGE = "https://app.test/painel?x=1"
-- roda um pedido; answer(n, pedido) devolve codigo, texto, cabecalhos
local function run(req, answer)
  local sent, out = {}, {}
  fetch(req.page or PAGE, req, function(url, method, headers, body, on)
    sent[#sent + 1] = {url = url, method = method, h = headers, body = body}
    local code, text, got = answer(#sent, sent[#sent])
    on(code or 200, text or "", "text/plain", got or {})
  end, function(code, text, kind, final, got) out.code, out.text, out.final, out.got = code, text, final, got end)
  return out, sent
end
local function ok() return 200, "ok" end

data.set("https://app.test/", "sid=1; Path=/")
data.set("https://api.test/", "w=2; SameSite=None; Secure; Path=/")
local out, sent = run({url = "https://app.test/a", method = "GET", cred = "same-origin"}, ok)
eq(sent[1].h.Cookie, "sid=1", "mesma origem leva cookie")
eq(sent[1].h.Origin, nil, "GET na mesma origem sem Origin")
eq(sent[1].h.Referer, PAGE, "Referer inteiro na mesma origem")
eq(sent[1].h["User-Agent"], "nexus", "cabecalhos do navegador")
out, sent = run({url = "https://app.test/a", method = "GET", cred = "omit"}, ok)
eq(sent[1].h.Cookie, nil, "omit nao leva cookie")
out, sent = run({url = "https://app.test/a", method = "POST", body = "b", cred = "same-origin"}, ok)
eq(sent[1].h.Origin, "https://app.test", "POST leva Origin")
eq(#sent, 1, "mesma origem sem preflight")

-- outra origem
local function cors(extra)
  return function()
    local got = {["Access-Control-Allow-Origin"] = "https://app.test", ["X-Total"] = "7", ["X-Seg"] = "1", ["Set-Cookie"] = "n=3; SameSite=None; Secure; Path=/"}
    for k, v in pairs(extra or {}) do got[k] = v end
    return 200, "segredo", got
  end
end
out, sent = run({url = "https://api.test/d", method = "GET", cred = "same-origin"}, ok)
eq(out.code, 0, "sem Access-Control-Allow-Origin a resposta nao e entregue")
eq(sent[1].h.Cookie, nil, "outra origem sem include nao leva cookie")
eq(sent[1].h.Origin, "https://app.test", "outra origem leva Origin")
eq(sent[1].h.Referer, "https://app.test/", "Referer so com a origem")
out = run({url = "https://api.test/d", method = "GET", cred = "same-origin"}, cors{["Access-Control-Allow-Origin"] = "*", ["Access-Control-Expose-Headers"] = "X-Total"})
eq(out.text, "segredo", "* vale sem credenciais")
eq(out.got["x-total"], "7", "cabecalho exposto")
eq(out.got["x-seg"], nil, "cabecalho nao exposto escondido")
eq(out.got["set-cookie"], nil, "Set-Cookie nunca aparece")
eq(data.header("https://api.test/"), "w=2", "sem include nao grava o cookie da outra origem")
out, sent = run({url = "https://api.test/d", method = "GET", cred = "include"}, cors())
eq(out.code, 0, "include sem Allow-Credentials falha")
eq(sent[1].h.Cookie, "w=2", "include leva o cookie da outra origem")
out = run({url = "https://api.test/d", method = "GET", cred = "include"}, cors{["Access-Control-Allow-Origin"] = "*", ["Access-Control-Allow-Credentials"] = "true"})
eq(out.code, 0, "include nao aceita *")
out = run({url = "https://api.test/d", method = "GET", cred = "include"}, cors{["Access-Control-Allow-Credentials"] = "true"})
eq(out.text, "segredo", "include com os dois cabecalhos entrega")
eq(data.header("https://api.test/"), "w=2; n=3", "e grava o cookie (tambem das recusadas, como no navegador)")

-- preflight: o servidor de outra origem tem que aceitar antes de um pedido que um formulario nao faria
out, sent = run({url = "https://api.test/d", method = "DELETE", cred = "include"}, function() return 200, "", {} end)
eq(#sent, 1, "recusado no preflight: o DELETE nem sai")
eq(sent[1].method, "OPTIONS", "preflight")
eq(sent[1].h.Cookie, nil, "preflight sem cookie")
eq(out.code, 0, "falha")
local allow = {["Access-Control-Allow-Origin"] = "https://app.test", ["Access-Control-Allow-Credentials"] = "true",
  ["Access-Control-Allow-Methods"] = "PUT, DELETE", ["Access-Control-Allow-Headers"] = "content-type, x-csrf"}
local json = {["Content-Type"] = "application/json", ["X-CSRF"] = "t"}
out, sent = run({url = "https://api.test/d", method = "PUT", body = "{}", headers = json, cred = "include"}, function() return 204, "", allow end)
eq(#sent, 2, "preflight e pedido")
eq(sent[1].h["Access-Control-Request-Method"], "PUT", "metodo pedido")
eq(sent[1].h["Access-Control-Request-Headers"], "content-type,x-csrf", "cabecalhos pedidos")
eq(sent[2].body, "{}", "corpo vai")
eq(sent[2].h["X-CSRF"], "t", "cabecalho vai")
out, sent = run({url = "https://api.test/d", method = "PATCH", cred = "include"}, function() return 204, "", allow end)
eq(#sent, 1, "metodo fora da lista")
out, sent = run({url = "https://api.test/d", method = "POST", body = "a", headers = {["Content-Type"] = "text/plain;charset=UTF-8"}, cred = "same-origin"}, cors())
eq(#sent, 1, "POST simples sem preflight")

-- redirecionamentos, um salto de cada vez
local function chain(first, code)
  return function(n)
    if n == 1 then return code, "", {Location = first, ["Set-Cookie"] = "salto=" .. n .. "; Path=/"} end
    return 200, "fim"
  end
end
for _, code in ipairs{301, 302, 303} do
  out, sent = run({url = "https://app.test/login", method = "POST", body = "u=1", headers = {["Content-Type"] = "application/x-www-form-urlencoded"}, cred = "same-origin"}, chain("/painel", code))
  eq(sent[2].method, "GET", code .. " vira GET")
  eq(sent[2].body, nil, code .. " sem corpo")
  eq(sent[2].h["Content-Type"], nil, code .. " sem tipo")
  eq(sent[2].h.Cookie:find("salto=1", 1, true) ~= nil, true, "o cookie do 302 vale no salto seguinte")
  eq(out.final, "https://app.test/painel", "endereco final")
end
for _, code in ipairs{307, 308} do
  out, sent = run({url = "https://app.test/login", method = "POST", body = "u=1", cred = "same-origin"}, chain("/v2", code))
  eq(sent[2].method .. " " .. sent[2].body, "POST u=1", code .. " mantem metodo e corpo")
end
out, sent = run({url = "https://app.test/sai", method = "GET", cred = "same-origin"}, chain("https://api.test/y", 302))
eq(sent[2].h.Cookie, nil, "cookie nao segue para outra origem")
eq(sent[2].h.Origin, "https://app.test", "o salto para outra origem leva Origin")
eq(out.code, 0, "e passa pelo CORS")
out, sent = run({url = "https://app.test/volta", method = "GET", cred = "same-origin"}, function() return 302, "", {Location = "/volta"} end)
eq(#sent, 21, "limite de saltos")
eq(out.code, 0, "laco falha")
-- script classico (sem credenciais definidas): sem CORS, cookie do destino
out, sent = run({url = "https://api.test/s.js", method = "GET"}, ok)
eq(out.text, "ok", "script de outra origem roda")
eq(sent[1].h.Cookie, "w=2; n=3", "com os cookies SameSite=None dele")
eq(sent[1].h.Origin, nil, "sem Origin")
assert(fails == 0, "falharam " .. fails)
print("CORS OK")
