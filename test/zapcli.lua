-- a pagina do Zap no navegador de verdade, com um WebSocket de mentira comandado daqui
-- "mon" repete o roteiro no tamanho do monitor; sem argumento faz os dois
_ENV = _ENV or _G
if jit then jit.off() end
local mon = arg and arg[1] == "mon"
dofile("test/sim.lua")
MON = nil MONS.right = nil
if mon then PC.w, PC.h = 164, 52 end
local tag = mon and "-mon" or "-pc"
local function photo(name) shot(PC, "zap-" .. name .. tag) end

-- o WebSocket falso manda cada quadro por POST /ws e recebe na resposta o que o roteiro enfileirou
local FAKE = [==[<script>
window.nexus = {ticket: function (c) { return Promise.resolve('bil-' + c) }};
window.WebSocket = function (url) {
  var ws = this, dead = false, seq = 0;
  function post(d) {
    fetch('https://zap.test/ws?' + (++seq), {method: 'POST', body: d}).then(function (r) { return r.text() }).then(function (t) {
      JSON.parse(t).forEach(function (f) {
        if (dead) return;
        if (f === 'close') { dead = true; clearInterval(poll); ws.readyState = 3; ws.onclose() } else ws.onmessage({data: JSON.stringify(f)});
      });
    });
  }
  var poll;
  ws.send = post;
  ws.readyState = 0;
  setTimeout(function () { ws.readyState = 1; ws.onopen(); poll = setInterval(function () { post('poll') }, 100) }, 10);
};
</script>]==]
local function file(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
local sent, inbox = {}, {}
local notes = 0 -- o speaker de mentira
peripheral = {getNames = function() return {"left"} end, hasType = function(_, t) return t == "speaker" end,
  wrap = function() return {playNote = function() notes = notes + 1 return true end} end}
local function push(s) inbox[#inbox + 1] = s end
http.get = function(o)
  local path = o.url:match("^https://zap%.test(.*)$")
  local body, kind = "", "text/plain"
  if path == "/" then body, kind = file("src/nexus/zap/client.html"):gsub("<script src", function() return FAKE .. "<script src" end, 1), "text/html"
  elseif path == "/client.js" then body, kind = file("src/nexus/zap/client.js"), "text/javascript"
  elseif path and path:find("^/ws") then
    if o.body ~= "poll" then sent[#sent + 1] = o.body end
    body, kind = "[" .. table.concat(inbox, ",") .. "]", "application/json"
    inbox = {}
  end
  return {getResponseHeaders = function() return {["Content-Type"] = kind .. "; charset=utf-8"} end,
    readAll = function() return body end, getResponseCode = function() return 200 end, close = function() end}
end

local timers, id = {}, 0
os.startTimer = function(s) id = id + 1 timers[id] = os.clock() + s return id end
os.cancelTimer = function(i) timers[i] = nil end
local function due() for k, at in pairs(timers) do if os.clock() >= at then timers[k] = nil Q[#Q + 1] = {"timer", k} end end end
local log = ""
fs.open = function(p) return {write = function(s) if p:find("js.log", 1, true) then log = log .. s end end, close = function() end} end

local function screen() local t = {} for y = 1, PC.h do t[#t + 1] = PC.rows[y] and PC.rows[y][1] or "" end return table.concat(t, "\n") end
local function find(s) for y = 1, PC.h do local x = PC.rows[y] and PC.rows[y][1]:find(s, 1, true) if x then return x, y end end end
local function fail(what) print(screen()) print(log:sub(1, 2000)) print(table.concat(sent, "\n")) error("falhou: " .. what, 0) end
local function frame(pat, from) for i = from or 1, #sent do if sent[i]:find(pat) then return sent[i], i end end end

local script = coroutine.wrap(function()
  local function wait(pred, what)
    local t = os.clock()
    while not pred() do
      if os.clock() - t > 4 then fail(what) end
      coroutine.yield({"nada"})
    end
  end
  local function see(s) wait(function() return find(s) end, "devia mostrar " .. s) end
  local function gone(s) wait(function() return not find(s) end, "nao devia mostrar " .. s) end
  local function got(pat, from) local f, i wait(function() f, i = frame(pat, from) return f end, "quadro " .. pat) return f, i end
  local function tap(s) see(s) local x, y = find(s) coroutine.yield({"mouse_click", 1, x, y}) coroutine.yield({"mouse_up", 1, x, y}) end
  local function typed(s) for c in s:gmatch(".") do coroutine.yield({"char", c}) end end
  local function enter() coroutine.yield({"key", "enter"}) coroutine.yield({"key_up", "enter"}) end

  got('"t":"hello"')
  push('{"t":"auth"}')
  see("Abra a tela") gone("conectando") photo("entrar")
  tap("______") typed("123456") enter()
  got('"t":"link","code":"123456"')

  local msgs = {}
  for i = 1, 60 do msgs[#msgs + 1] = ('{"seq":%d,"conv":"b","from":"%s","text":"recado numero %d","at":0}'):format(i, i % 2 == 0 and "a" or "b", i) end
  msgs[#msgs + 1] = '{"seq":61,"conv":"g1","from":"c","text":"alguem traz ferro?","at":0}'
  msgs[#msgs + 1] = '{"seq":62,"conv":"b","from":"b","text":"<b>nao e negrito</b>","at":0}'
  local convs = '[{"id":"b","name":"Bia","group":false,"got":60,"read":60,"mine":60},{"id":"g1","name":"Base","group":true,"got":0,"read":0,"mine":0}]'
  local people = '[{"id":"b","name":"Bia","on":true},{"id":"c","name":"Caio","on":false}]'
  local function ready(extra) push('{"t":"ready","me":{"id":"a","name":"Ana"},"token":"tok123","people":' .. people .. ',"convs":' .. convs .. ',"msgs":[' .. extra .. ']}') end
  ready(table.concat(msgs, ","))
  see("Base") see("Caio") see("online") see("Caio: alguem") gone("______")
  see("(1)") photo("lista")
  got('"t":"got","seq":62')

  tap("Bia")
  see("<b>nao e negrito</b>") see("recado numero 60") gone("recado numero 1 ")
  got('"t":"read","conv":"b","seq":62')
  if not find("Mensagem") then fail("o campo de texto tem de caber na tela junto com o fim do historico") end

  tap("Mensagem") typed("ola mundo")
  got('"t":"typing","to":"b"')
  enter()
  local f = got('"t":"send"')
  local cid = f:match('"cid":"([%w_-]+)"')
  if not cid or not f:find('"text":"ola mundo"', 1, true) then fail("envio: " .. f) end
  see("ola mundo") see("enviando") photo("conversa")
  push('{"t":"msg","m":{"seq":63,"conv":"b","from":"a","text":"ola mundo","at":0,"cid":"' .. cid .. '"}}')
  push('{"t":"ack","cid":"' .. cid .. '","seq":63}')
  see("enviado") gone("enviando")
  push('{"t":"conv","conv":{"id":"b","name":"Bia","group":false,"got":63,"read":60,"mine":63}}')
  see("entregue")
  push('{"t":"conv","conv":{"id":"b","name":"Bia","group":false,"got":63,"read":63,"mine":63}}')
  see("lido")
  push('{"t":"typing","conv":"b","from":"b"}')
  see("Bia digitando")
  gone("Bia digitando")

  -- cai com uma mensagem sem confirmacao: volta, pede desde a ultima e reenvia com o mesmo id
  typed("sumiu") enter()
  local f2, i2 = got('"text":"sumiu"')
  local cid2 = f2:match('"cid":"([%w_-]+)"')
  push('"close"')
  see("reconectando")
  local hello = got('"t":"hello"', i2)
  if not (hello:find('"token":"tok123"', 1, true) and hello:find('"after":63', 1, true)) then fail("volta: " .. hello) end
  ready('')
  local again = got('"text":"sumiu"', i2 + 1)
  if not again:find(cid2, 1, true) then fail("reenvio com outro id: " .. again) end
  push('{"t":"msg","m":{"seq":64,"conv":"b","from":"a","text":"sumiu","at":0,"cid":"' .. cid2 .. '"}}')
  push('{"t":"ack","cid":"' .. cid2 .. '","seq":64}')
  gone("enviando")
  local _, n = screen():gsub("sumiu env", "") if n ~= 1 then fail("duplicou: " .. n) end

  -- chamada recebida: toca (tela e speaker), atende e as letras aparecem na hora
  push('{"t":"ring","name":"Bia"}')
  see("Bia est\225 chamando") wait(function() return notes >= 2 end, "o speaker toca") photo("toque")
  tap("Atender") got('"t":"answer","ok":true')
  push('{"t":"talk","name":"Bia"}')
  see("Ao vivo com Bia")
  local mark = #sent
  tap("Escreva") typed("oi")
  got('"t":"draft","text":"o"', mark) got('"t":"draft","text":"oi"', mark)
  push('{"t":"draft","text":"che","line":false}') see("Bia: che")
  push('{"t":"draft","text":"cheguei","line":false}') see("Bia: cheguei")
  push('{"t":"draft","text":"cheguei","line":true}')
  enter() got('"t":"draft","text":"oi","line":true', mark)
  push('{"t":"draft","text":"oi","line":true,"mine":true}')
  see("Ana: oi") typed("tudo") see("tudo") photo("chamada")
  tap("Desligar") got('"t":"hang"')
  push('{"t":"end","why":"desligou"}')
  see("desligou") see("recado numero 60")
  if not mon then tap("Voltar") end
  tap("Novo grupo") tap("[ ] Bia") see("[x] Bia") tap("Nome do grupo") typed("Mina") tap("Criar")
  got('"t":"group","name":"Mina","members":%["b"%]')
  push('{"t":"conv","conv":{"id":"g2","name":"Mina","group":true,"got":0,"read":0,"mine":0}}')
  push('{"t":"made","conv":"g2"}')
  see("Mina")
  local c = notes
  local t = os.clock() while os.clock() - t < 2.5 do due() coroutine.yield({"nada"}) end
  if notes > c then fail("continuou tocando depois de encerrar") end

  -- o servidor nao gravou: o texto nao se perde, vai de novo com o mesmo id
  tap("Mensagem") typed("guarde") enter()
  local f3, i3 = got('"text":"guarde"')
  local cid3 = f3:match('"cid":"([%w_-]+)"')
  push('{"t":"error","code":"disk","cid":"' .. cid3 .. '"}')
  see("conseguiu gravar") see("enviando")
  local retry = got('"text":"guarde"', i3 + 1)
  if not retry:find(cid3, 1, true) then fail("repetiu com outro id: " .. retry) end

  -- o token deixou de valer: nada do jogador anterior fica para o proximo
  push('{"t":"auth"}')
  see("Abra a tela")
  push('{"t":"ready","me":{"id":"c","name":"Caio"},"token":"tok999","people":[],"convs":[],"msgs":[]}')
  see("Zap Caio") gone("recado") gone("Mina") gone("Base") gone("guarde")

  -- com desafio e navegador que da bilhete, entra sem codigo
  local n = #sent
  push('{"t":"auth","challenge":"abc"}')
  got('"t":"ticket","ticket":"bil%-abc"', n + 1)
  DONE = true
end)
function IDLE()
  due()
  if #Q > 0 then return table.remove(Q, 1) end
  if DONE then return nil end
  return script()
end
local ok, err = pcall(assert(loadfile("/nexus/web.lua")), "https://zap.test/")
if not ok then print(tostring(err)) os.exit(1) end
if not DONE then print(screen()) print(log) print("falhou: parou cedo") os.exit(1) end
if not mon then
  local r = os.execute((arg[-1] and arg[-1] ~= "" and arg[-1] or "luajit") .. " test/zapcli.lua mon")
  if r ~= 0 and r ~= true then print("falhou no tamanho do monitor") os.exit(1) end
end
print(mon and "monitor OK" or "ZAPCLI OK")
