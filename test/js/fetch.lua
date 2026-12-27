-- fetch/XHR: metodo, cabecalhos, corpo, cabecalhos da resposta, cookies e cancelamento
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local cases = {
  {"relativo", "fetch('/eco').then(r=>r.text()).then(s=>t(s==='GET||||'))"},
  {"base href", "fetch('rel').then(r=>r.text()).then(a=>{const x=new XMLHttpRequest();x.onload=()=>t(a==='/api/rel'&&x.responseText==='/api/rel'&&new Request('z').url==='https://exemplo.test/api/z');x.open('GET','rel');x.send()}).catch(e=>say(String(e)))"},
  {"metodo, cabecalhos e corpo", "fetch('/eco',{method:'put',headers:{'X-Token':'a','Content-Type':'application/json',Cookie:'x=1',Host:'h',Origin:'o','Sec-Fetch-Mode':'x'},body:'{}'}).then(r=>r.text()).then(s=>t(s==='PUT|a|application/json||{}'))"},
  {"corpo em texto ganha o tipo", "fetch('/eco',{method:'POST',body:'oi'}).then(r=>r.text()).then(s=>t(s==='POST||text/plain;charset=UTF-8||oi'))"},
  {"URLSearchParams", "fetch('/eco',{method:'DELETE',body:new URLSearchParams({a:'1 2'})}).then(r=>r.text()).then(s=>t(s==='DELETE||application/x-www-form-urlencoded;charset=UTF-8||a=1+2'||s==='DELETE||application/x-www-form-urlencoded;charset=UTF-8||a=1%202'))"},
  {"cabecalhos da resposta", "fetch('/h').catch(e=>say(String(e))).then(r=>t(r.headers.get('X-Total')==='7'&&r.headers.get('content-type')==='text/plain'&&r.headers.get('set-cookie')===null&&[...r.headers.keys()].includes('x-total'))).catch(e=>say(String(e)))"},
  {"XHR", "const x=new XMLHttpRequest();x.onload=()=>t(x.getResponseHeader('X-TOTAL')==='7'&&x.getResponseHeader('nada')===null&&x.getAllResponseHeaders().includes('x-total: 7\\r\\n'));x.open('GET','/h');x.send()"},
  {"cookies", "fetch('/login').then(()=>{t(document.cookie.includes('vis=1')&&!document.cookie.includes('seg')&&!document.cookie.includes('fora'));return fetch('/quem')}).then(r=>r.text()).then(a=>fetch('/quem',{credentials:'omit'}).then(r=>r.text()).then(b=>fetch('https://outro.test/quem',{credentials:'include'}).then(r=>r.text()).then(c=>say2(a,b,c))))"},
  {"cancelar", "const c=new AbortController();fetch('/h',{signal:c.signal}).then(()=>t(false),e=>t(e.name==='AbortError'));c.abort()"},
}
local html, got = {"<head><base href='/api/'></head><body><p>x</p>"}, {}
for i, c in ipairs(cases) do
  html[#html + 1] = "<script>(()=>{const say=(s)=>fetch('https://r.test/" .. i .. "/'+encodeURIComponent(s));" ..
    "const say2=(a,b,c)=>say(a+'|'+b+'|'+c);const t=(v)=>say(v?'ok':'errado');try{" .. c[2] .. "}catch(e){say(String(e))}})()</script>"
end
local function low(h) local o = {} for k, v in pairs(h or {}) do o[k:lower()] = v end return o end
http.get = function(o)
  local i, s = o.url:match("^https://r%.test/(%d+)/(.*)")
  if i then got[tonumber(i)] = s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end) end
  local h, head, b = low(o.headers), {["Content-Type"] = "text/plain"}, ""
  -- o aviso do resultado vai para outra origem: sem CORS a promessa dele falharia
  if i then head["Access-Control-Allow-Origin"] = "https://exemplo.test" end
  if o.url == "https://exemplo.test/" then head["Content-Type"], b = "text/html", table.concat(html)
  elseif o.url:find("/rel$") then b = o.url:match("test(/.*)")
  elseif o.url:find("/eco$") then
    -- o Origin e do navegador, nunca o que o script tentou mandar
    assert(not (h.cookie == "x=1" or h.host or h.origin ~= (o.method ~= "GET" and "https://exemplo.test" or nil) or h["sec-fetch-mode"]), "cabecalho proibido")
    b = table.concat({o.method or "GET", h["x-token"] or "", h["content-type"] or "", "", o.body or ""}, "|")
  elseif o.url:find("/h$") then head["X-Total"], head["Set-Cookie"] = "7", "a=b"
  elseif o.url:find("/login$") then head["Set-Cookie"] = "vis=1; Path=/; Expires=Wed, 21 Oct 2099 07:28:00 GMT,seg=2; HttpOnly,fora=3; Max-Age=0"
  elseif o.url:find("/quem$") then b = h.cookie or "-"
    if o.url:find("outro") then head["Access-Control-Allow-Origin"], head["Access-Control-Allow-Credentials"] = "https://exemplo.test", "true" end
  end
  return {getResponseHeaders = function() return head end, readAll = function() return b end,
    getResponseCode = function() return 200 end, close = function() end}
end
MON, MONS.right = nil, nil
local n = 0
function IDLE() if #Q > 0 then return table.remove(Q, 1) end n = n + 1 if n < 800 then return {"nada"} end end
assert(loadfile("/nexus/web.lua"))("https://exemplo.test/")
local bad = 0
for i, c in ipairs(cases) do
  local want = c[1] == "cookies" and nil or "ok"
  local ok = got[i] == want
  if c[1] == "cookies" and got[i] then
    local a, b, z = got[i]:match("^(.-)|(.-)|(.-)$")
    ok = a and a:find("vis=1", 1, true) and a:find("seg=2", 1, true) and a:find("a=b", 1, true) and not a:find("fora", 1, true) and b == "-" and z == "-"
  end
  if not ok then bad = bad + 1 print("FALHA " .. c[1] .. ": " .. tostring(got[i])) end
end
assert(bad == 0, bad .. " falhas")
print("FETCH OK")
