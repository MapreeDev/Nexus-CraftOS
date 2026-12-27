-- script requests: cookies, redirects, CORS and preflight, without a browser
dofile("test/env.lua")
os.epoch = function() return os.time() * 1000 end
local data = assert(loadfile("src/nexus/sitedata.lua"))()
local W = dofile("src/nexus/webnet.lua")
local fetch = assert(loadfile("src/nexus/fetch.lua"))(data, W.resolve, {["User-Agent"] = "nexus"})
local fails = 0
local function eq(a, b, m) if a ~= b then fails = fails + 1 print("FAILED " .. m .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end end
local PAGE = "https://app.test/painel?x=1"
-- runs a request; answer(n, request) returns code, text, headers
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
eq(sent[1].h.Cookie, "sid=1", "same origin sends cookie")
eq(sent[1].h.Origin, nil, "GET same origin without Origin")
eq(sent[1].h.Referer, PAGE, "full Referer same origin")
eq(sent[1].h["User-Agent"], "nexus", "browser headers")
out, sent = run({url = "https://app.test/a", method = "GET", cred = "omit"}, ok)
eq(sent[1].h.Cookie, nil, "omit sends no cookie")
out, sent = run({url = "https://app.test/a", method = "POST", body = "b", cred = "same-origin"}, ok)
eq(sent[1].h.Origin, "https://app.test", "POST sends Origin")
eq(#sent, 1, "same origin without preflight")

-- other origin
local function cors(extra)
  return function()
    local got = {["Access-Control-Allow-Origin"] = "https://app.test", ["X-Total"] = "7", ["X-Seg"] = "1", ["Set-Cookie"] = "n=3; SameSite=None; Secure; Path=/"}
    for k, v in pairs(extra or {}) do got[k] = v end
    return 200, "segredo", got
  end
end
out, sent = run({url = "https://api.test/d", method = "GET", cred = "same-origin"}, ok)
eq(out.code, 0, "without Access-Control-Allow-Origin the response is not delivered")
eq(sent[1].h.Cookie, nil, "other origin without include sends no cookie")
eq(sent[1].h.Origin, "https://app.test", "other origin sends Origin")
eq(sent[1].h.Referer, "https://app.test/", "Referer only with the origin")
out = run({url = "https://api.test/d", method = "GET", cred = "same-origin"}, cors{["Access-Control-Allow-Origin"] = "*", ["Access-Control-Expose-Headers"] = "X-Total"})
eq(out.text, "segredo", "* works without credentials")
eq(out.got["x-total"], "7", "exposed header")
eq(out.got["x-seg"], nil, "unexposed header hidden")
eq(out.got["set-cookie"], nil, "Set-Cookie never appears")
eq(data.header("https://api.test/"), "w=2", "without include does not store the other origin's cookie")
out, sent = run({url = "https://api.test/d", method = "GET", cred = "include"}, cors())
eq(out.code, 0, "include without Allow-Credentials fails")
eq(sent[1].h.Cookie, "w=2", "include sends the other origin's cookie")
out = run({url = "https://api.test/d", method = "GET", cred = "include"}, cors{["Access-Control-Allow-Origin"] = "*", ["Access-Control-Allow-Credentials"] = "true"})
eq(out.code, 0, "include does not accept *")
out = run({url = "https://api.test/d", method = "GET", cred = "include"}, cors{["Access-Control-Allow-Credentials"] = "true"})
eq(out.text, "segredo", "include with both headers delivers")
eq(data.header("https://api.test/"), "w=2; n=3", "and stores the cookie (also from refused ones, as the browser does)")

-- preflight: the other origin's server must accept before a request a form would not make
out, sent = run({url = "https://api.test/d", method = "DELETE", cred = "include"}, function() return 200, "", {} end)
eq(#sent, 1, "refused in preflight: DELETE is not even sent")
eq(sent[1].method, "OPTIONS", "preflight")
eq(sent[1].h.Cookie, nil, "preflight without cookie")
eq(out.code, 0, "fails")
local allow = {["Access-Control-Allow-Origin"] = "https://app.test", ["Access-Control-Allow-Credentials"] = "true",
  ["Access-Control-Allow-Methods"] = "PUT, DELETE", ["Access-Control-Allow-Headers"] = "content-type, x-csrf"}
local json = {["Content-Type"] = "application/json", ["X-CSRF"] = "t"}
out, sent = run({url = "https://api.test/d", method = "PUT", body = "{}", headers = json, cred = "include"}, function() return 204, "", allow end)
eq(#sent, 2, "preflight and request")
eq(sent[1].h["Access-Control-Request-Method"], "PUT", "requested method")
eq(sent[1].h["Access-Control-Request-Headers"], "content-type,x-csrf", "requested headers")
eq(sent[2].body, "{}", "body goes")
eq(sent[2].h["X-CSRF"], "t", "header goes")
out, sent = run({url = "https://api.test/d", method = "PATCH", cred = "include"}, function() return 204, "", allow end)
eq(#sent, 1, "method outside the list")
out, sent = run({url = "https://api.test/d", method = "POST", body = "a", headers = {["Content-Type"] = "text/plain;charset=UTF-8"}, cred = "same-origin"}, cors())
eq(#sent, 1, "simple POST without preflight")

-- redirects, one hop at a time
local function chain(first, code)
  return function(n)
    if n == 1 then return code, "", {Location = first, ["Set-Cookie"] = "salto=" .. n .. "; Path=/"} end
    return 200, "fim"
  end
end
for _, code in ipairs{301, 302, 303} do
  out, sent = run({url = "https://app.test/login", method = "POST", body = "u=1", headers = {["Content-Type"] = "application/x-www-form-urlencoded"}, cred = "same-origin"}, chain("/painel", code))
  eq(sent[2].method, "GET", code .. " becomes GET")
  eq(sent[2].body, nil, code .. " without body")
  eq(sent[2].h["Content-Type"], nil, code .. " without type")
  eq(sent[2].h.Cookie:find("salto=1", 1, true) ~= nil, true, "the 302 cookie applies to the next hop")
  eq(out.final, "https://app.test/painel", "final address")
end
for _, code in ipairs{307, 308} do
  out, sent = run({url = "https://app.test/login", method = "POST", body = "u=1", cred = "same-origin"}, chain("/v2", code))
  eq(sent[2].method .. " " .. sent[2].body, "POST u=1", code .. " keeps method and body")
end
out, sent = run({url = "https://app.test/sai", method = "GET", cred = "same-origin"}, chain("https://api.test/y", 302))
eq(sent[2].h.Cookie, nil, "cookie does not follow to another origin")
eq(sent[2].h.Origin, "https://app.test", "the hop to another origin sends Origin")
eq(out.code, 0, "and goes through CORS")
out, sent = run({url = "https://app.test/volta", method = "GET", cred = "same-origin"}, function() return 302, "", {Location = "/volta"} end)
eq(#sent, 21, "hop limit")
eq(out.code, 0, "loop fails")
-- classic script (no credentials set): no CORS, the target's cookie
out, sent = run({url = "https://api.test/s.js", method = "GET"}, ok)
eq(out.text, "ok", "other-origin script runs")
eq(sent[1].h.Cookie, "w=2; n=3", "with its SameSite=None cookies")
eq(sent[1].h.Origin, nil, "without Origin")
assert(fails == 0, "failures " .. fails)
print("CORS OK")
