-- the Zap page in a real browser, with a fake WebSocket driven from here
-- "mon" repeats the script at the monitor size; no argument runs both
_ENV = _ENV or _G
if jit then jit.off() end
local mon = arg and arg[1] == "mon"
dofile("test/sim.lua")
MON = nil MONS.right = nil
if mon then PC.w, PC.h = 164, 52 end
local tag = mon and "-mon" or "-pc"
local function photo(name) shot(PC, "zap-" .. name .. tag) end

-- the fake WebSocket sends each frame by POST /ws and gets back what the script queued
local FAKE = [==[<script>
window.nexus = {ticket: function (c) { return Promise.resolve('bil-' + c) }};
window.WebSocket = function (url) {
  var ws = this, dead = false, seq = 0;
  function post(d) {
    fetch('https://zap.test/ws?' + (++seq), {method: 'POST', body: d}).then(function (r) { return r.text() }).then(function (t) {
      JSON.parse(t).forEach(function (f) {
        if (dead) return;
        if (f.ask) post('answer ' + new Function('return ' + f.ask)());
        else if (f === 'close') { dead = true; clearInterval(poll); ws.readyState = 3; ws.onclose() } else ws.onmessage({data: JSON.stringify(f)});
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
local notes = 0 -- the fake speaker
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

-- the page sees today's date (the simulator's epoch starts at zero)
local started = os.time() * 1000
os.epoch = function() return started + os.clock() * 1000 end
local timers, id = {}, 0
os.startTimer = function(s) id = id + 1 timers[id] = os.clock() + s return id end
os.cancelTimer = function(i) timers[i] = nil end
local function due() for k, at in pairs(timers) do if os.clock() >= at then timers[k] = nil Q[#Q + 1] = {"timer", k} end end end
local log = ""
fs.open = function(p) return {write = function(s) if p:find("js.log", 1, true) then log = log .. s end end, close = function() end} end

local function screen() local t = {} for y = 1, PC.h do t[#t + 1] = PC.rows[y] and PC.rows[y][1] or "" end return table.concat(t, "\n") end
local function find(s, top) for y = top or 1, PC.h do local x = PC.rows[y] and PC.rows[y][1]:find(s, 1, true) if x then return x, y end end end
local function fail(what) print(screen()) print(log:sub(1, 2000)) print(table.concat(sent, "\n")) error("failed: " .. what, 0) end
-- colour of the first letter of s on the screen
local function colour(s) local x, y = find(s) return x and PC.rows[y][2]:sub(x, x) end
local function frame(pat, from) for i = from or 1, #sent do if sent[i]:find(pat) then return sent[i], i end end end

local script = coroutine.wrap(function()
  local function wait(pred, what)
    local t = os.clock()
    while not pred() do
      if os.clock() - t > 4 then fail(what) end
      coroutine.yield({"nada"})
    end
  end
  local function see(s) wait(function() return find(s) end, "should show " .. s) end
  local function gone(s) wait(function() return not find(s) end, "should not show " .. s) end
  local function got(pat, from) local f, i wait(function() f, i = frame(pat, from) return f end, "frame " .. pat) return f, i end
  local function tap(s) see(s) local x, y = find(s) coroutine.yield({"mouse_click", 1, x, y}) coroutine.yield({"mouse_up", 1, x, y}) end
  -- the button of the chat header, not the one of the browser
  local function back() local x, y = find("<", 2) if not x then fail("no back button") end coroutine.yield({"mouse_click", 1, x, y}) coroutine.yield({"mouse_up", 1, x, y}) see("Novo grupo") end
  local function typed(s) for c in s:gmatch(".") do coroutine.yield({"char", c}) end end
  local function enter() coroutine.yield({"key", "enter"}) coroutine.yield({"key_up", "enter"}) end
  -- what a JavaScript expression is worth on the page
  local function ask(js)
    local n = #sent
    push('{"ask":"' .. js:gsub('"', '\\"') .. '"}')
    local f = got("^answer ", n + 1)
    return f:sub(8)
  end
  local function count(sel) return tonumber(ask("document.querySelectorAll('" .. sel .. "').length")) end
  local function mark(sel) ask("Array.prototype.forEach.call(document.querySelectorAll('" .. sel .. "'), function (e) { e.setAttribute('data-old', '') })") end

  got('"t":"hello"')
  push('{"t":"auth"}')
  see("Abra a tela") gone("conectando") photo("entrar")
  tap("______") typed("123456") enter()
  got('"t":"link","code":"123456"')

  local msgs = {}
  local now = os.time() * 1000
  local function msg(seq, conv, from, text, at, cid)
    return ('{"seq":%d,"conv":"%s","from":"%s","text":"%s","at":%.0f%s}'):format(seq, conv, from, text, at or now, cid and ',"cid":"' .. cid .. '"' or "")
  end
  for i = 1, 60 do msgs[#msgs + 1] = msg(i, "b", i % 2 == 0 and "a" or "b", "recado numero " .. i, i <= 57 and now - 86400000 or now) end
  msgs[#msgs + 1] = msg(61, "g1", "c", "alguem traz ferro?")
  msgs[#msgs + 1] = msg(62, "b", "b", "<b>nao e negrito</b>")
  local convs = '[{"id":"b","name":"Bia","group":false,"got":60,"read":60,"mine":60},{"id":"g1","name":"Base","group":true,"members":3,"got":0,"read":0,"mine":0}]'
  local people = '[{"id":"b","name":"Bia","on":true},{"id":"c","name":"Caio","on":false}]'
  local function ready(extra) push('{"t":"ready","me":{"id":"a","name":"Ana"},"token":"tok123","people":' .. people .. ',"convs":' .. convs .. ',"msgs":[' .. extra .. ']}') end
  ready(table.concat(msgs, ","))
  see("Base") see("Caio") see("Caio: alguem") gone("______")
  if count("#convs .badge.on") ~= 2 then fail("unread badge on the two conversations with something new") end
  if count("#convs .dot.on") ~= 1 then fail("only who is online has the dot") end
  photo("lista")
  got('"t":"got","seq":62')

  tap("Bia")
  see("<b>nao e negrito</b>") see("recado numero 60") gone("recado numero 1 ")
  got('"t":"read","conv":"b","seq":62')
  see("online") see("Hoje") see("1 nova")
  if count("#msgs > *") > PC.h + 3 then fail("the page keeps only what can show: " .. count("#msgs > *")) end
  if not find("Mensagem") then fail("the text field must fit on screen together with the end of the history") end

  tap("Mensagem") typed("ola mundo")
  got('"t":"typing","to":"b"')
  enter()
  local f = got('"t":"send"')
  local cid = f:match('"cid":"([%w_-]+)"')
  if not cid or not f:find('"text":"ola mundo"', 1, true) then fail("send: " .. f) end
  see("ola mundo") wait(function() return count("#msgs .meta.sending") == 1 end, "pending") photo("conversa")
  local nodes, rows = count("#msgs > *"), count("#convs > *")
  mark("#msgs > *") mark("#convs > *")
  push('{"t":"msg","m":' .. msg(63, "b", "a", "ola mundo", nil, cid) .. '}')
  push('{"t":"ack","cid":"' .. cid .. '","seq":63}')
  wait(function() return count("#msgs .meta.sent") > 0 and count("#msgs .meta.sending") == 0 end, "sent")
  if count("#msgs > [data-old]") ~= nodes or count("#msgs > *") ~= nodes then fail("the confirmation rebuilds nothing") end
  see("ola mundo")
  push('{"t":"conv","conv":{"id":"b","name":"Bia","group":false,"got":63,"read":60,"mine":63}}')
  wait(function() return count("#msgs .meta.delivered") > 0 end, "delivered")
  local plain = colour(" vv")
  if not plain then fail("two ticks") end
  push('{"t":"conv","conv":{"id":"b","name":"Bia","group":false,"got":63,"read":63,"mine":63}}')
  wait(function() return count("#msgs .meta.delivered") == 0 and count("#msgs .meta.read") > 0 end, "read")
  push('{"t":"msg","m":' .. msg(64, "b", "b", "chegou agora") .. '}')
  see("chegou agora")
  if count("#msgs > [data-old]") < nodes - 2 then fail("appending rebuilds the list: " .. count("#msgs > [data-old]") .. " of " .. nodes) end
  if count("#convs > [data-old]") ~= rows then fail("the conversations are rebuilt") end
  push('{"t":"typing","conv":"b","from":"b"}')
  see("Bia digitando")
  gone("Bia digitando") see("online")

  -- drops with a message not yet confirmed: comes back, asks from the last one and resends with the same id
  typed("sumiu") enter()
  local f2, i2 = got('"text":"sumiu"')
  local cid2 = f2:match('"cid":"([%w_-]+)"')
  push('"close"')
  see("reconectando")
  local hello = got('"t":"hello"', i2)
  if not (hello:find('"token":"tok123"', 1, true) and hello:find('"after":64', 1, true)) then fail("back: " .. hello) end
  ready('')
  local again = got('"text":"sumiu"', i2 + 1)
  if not again:find(cid2, 1, true) then fail("resend with another id: " .. again) end
  push('{"t":"msg","m":' .. msg(65, "b", "a", "sumiu", nil, cid2) .. '}')
  push('{"t":"ack","cid":"' .. cid2 .. '","seq":65}')
  wait(function() return count("#msgs .meta.sending") == 0 end, "confirmed")
  if count("#msgs .msg.own.first") < 1 then fail("own messages grouped") end
  local _, n = screen():gsub("sumiu %d", "") if n ~= 1 then fail("duplicated: " .. n) end

  -- in a group each person is named once per run of messages
  if not mon then back() end
  tap("Base") see("3 membros") see("alguem traz ferro")
  push('{"t":"msg","m":' .. msg(66, "g1", "c", "e carvao") .. '}')
  see("e carvao")
  if count("#msgs .from") ~= 1 then fail("name repeated: " .. count("#msgs .from")) end
  push('{"t":"msg","m":' .. msg(67, "g1", "b", "eu levo") .. '}')
  see("eu levo")
  if count("#msgs .from") ~= 2 then fail("the other person is named") end
  photo("grupo")
  if not mon then back() end
  tap("Ana: sumiu")

  -- incoming call: rings (screen and speaker), is answered and the letters appear at once
  push('{"t":"ring","name":"Bia"}')
  see("Bia est\225 chamando") wait(function() return notes >= 2 end, "the speaker plays") photo("toque")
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
  if not find("Bia: cheguei") then fail("the live text has room for a few lines") end
  tap("Desligar") got('"t":"hang"')
  push('{"t":"end","why":"hung_up"}')
  see("desligou") see("sumiu")
  if not mon then back() end
  tap("Novo grupo") tap("[ ] Bia") see("[x] Bia") tap("Nome do grupo") typed("Mina") tap("Criar")
  got('"t":"group","name":"Mina","members":%["b"%]')
  push('{"t":"conv","conv":{"id":"g2","name":"Mina","group":true,"got":0,"read":0,"mine":0}}')
  push('{"t":"made","conv":"g2"}')
  see("Mina")
  local c = notes
  local t = os.clock() while os.clock() - t < 2.5 do due() coroutine.yield({"nada"}) end
  if notes > c then fail("kept ringing after ending") end

  -- the server did not store it: the text is not lost, it is sent again with the same id
  tap("Mensagem") typed("guarde") enter()
  local f3, i3 = got('"text":"guarde"')
  local cid3 = f3:match('"cid":"([%w_-]+)"')
  push('{"t":"error","code":"disk","cid":"' .. cid3 .. '"}')
  see("conseguiu gravar") wait(function() return count("#msgs .meta.sending") == 1 end, "still pending")
  local retry = got('"text":"guarde"', i3 + 1)
  if not retry:find(cid3, 1, true) then fail("retried with another id: " .. retry) end

  -- the token is no longer valid: nothing from the previous player stays for the next one
  push('{"t":"auth"}')
  see("Abra a tela")
  push('{"t":"ready","me":{"id":"c","name":"Caio"},"token":"tok999","people":[],"convs":[],"msgs":[]}')
  see("Zap") see("Caio") gone("recado") gone("Mina") gone("Base") gone("guarde")

  -- more people than fit: the game cannot scroll inside the page, so the list turns pages
  local many = {}
  for i = 1, 40 do many[i] = ('{"id":"p%d","name":"Gente%02d","on":false}'):format(i, i) end
  push('{"t":"people","people":[' .. table.concat(many, ",") .. ']}')
  see("Gente01") gone("Gente40") see("Novo grupo")
  for _ = 1, 20 do
    if find("Gente40") then break end
    local first = ask("document.querySelector('#convs > :not(.off)').textContent")
    tap("Mais")
    wait(function() return ask("document.querySelector('#convs > :not(.off)').textContent") ~= first end, "next page")
  end
  see("Gente40") photo("paginas")
  -- the same with the people to pick for a group: the page scrolls, and leaving stays reachable
  tap("Novo grupo") see("Gente01") see("Voltar") tap("Voltar") see("Novo grupo")

  -- with a challenge and a browser that gives a ticket, enters without a code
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
if not DONE then print(screen()) print(log) print("failed: stopped early") os.exit(1) end
if not mon then
  local r = os.execute((arg[-1] and arg[-1] ~= "" and arg[-1] or "luajit") .. " test/zapcli.lua mon")
  if r ~= 0 and r ~= true then print("failed at the monitor size") os.exit(1) end
end
print(mon and "monitor OK" or "ZAPCLI OK")
