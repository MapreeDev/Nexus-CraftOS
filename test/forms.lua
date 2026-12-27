-- formularios: o navegador de verdade, um servidor de mentira e os eventos do jogo
dofile("test/sim.lua")
local PAGE = [[<title>Form</title><style>body{margin:0;background:#fff}form{margin:0}</style>
<form action="/get"><input type=hidden name=h value="x y">
<label for=q>Busca</label> <input id=q name=q placeholder="digite aqui" value=ab><br>
Senha <input type=password name=s><br>
<label><input type=checkbox name=c value=1> Aceito</label><br>
<input type=radio name=r value=a checked> A <input type=radio id=rb name=r value=b> <label for=rb>Bee</label><br>
<select name=sel><option value=1>Um</option><option value=2 selected>Dois</option><option value=3>Tres</option></select><br>
<textarea name=t rows=3 cols=20>oi</textarea><br>
<input name=dis disabled value=nao><br>
<input name=longo size=6><br>
<input type=submit name=go value=Ir> <input type=submit name=outro value=Outro></form>
<form method=post action="/post"><input name=nome required placeholder=Nome> <button name=b value=ok>Salvar</button></form><div style="height:600px"></div>]]

local EXTRA = [[<title>Extra</title><style>body{margin:0;background:#fff}</style>
<form action="/get"><input type=range name=v min=0 max=10 value=5><br><input name=a value=ini><br>
<input type=checkbox name=c> marca<br><select name=s><option>x<option>y</select><br>
<fieldset disabled><input name=f value=trancado> <input type=checkbox name=fc checked></fieldset>
<input type=submit value=Ir> <input type=reset value=Zerar></form>]]
local log = {}
local function answer(code, body, headers)
  headers = headers or {}
  headers["Content-Type"] = "text/html; charset=utf-8"
  local r = {getResponseHeaders = function() return headers end, readAll = function() return body end,
    getResponseCode = function() return code end, close = function() end}
  return r
end
local function server(method, o)
  local path = o.url:match("^https://t%.test(.*)$")
  if not path then return nil, "fora" end
  log[#log + 1] = {method = method, path = path, body = o.body, headers = o.headers, redirect = o.redirect}
  if path == "/form" then return answer(200, PAGE) end
  if path == "/extra" then return answer(200, EXTRA) end
  if path == "/post" then
    return answer(302, "", {Location = "/ok", ["Set-Cookie"] = "sid=1; Path=/; Expires=Wed, 21 Oct 2037 07:28:00 GMT, t=2; Secure"})
  end
  return answer(200, "<title>Eco</title><p>recebido " .. path:match("^/%a+"))
end
http.get = function(o) return server("GET", o) end
http.post = function(o) return server("POST", o) end

local function find(t, s)
  for y = 1, t.h do
    local x = t.rows[y] and t.rows[y][1]:find(s, 1, true)
    if x then return x, y end
  end
end
local function screen(t) local out = {} for y = 1, t.h do out[#out + 1] = t.rows[y] and t.rows[y][1] or "" end return table.concat(out, "\n") end
local fails = 0
local function eq(a, b, m) if a ~= b then fails = fails + 1 print("FALHOU " .. m .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end end
local function has(s, m) for _, t in ipairs{MON, PC} do eq(find(t, s) ~= nil, true, m .. " (" .. (t == MON and "monitor" or "computador") .. ": falta '" .. s .. "')") end end
local function hasnt(s, m) for _, t in ipairs{MON, PC} do eq(find(t, s), nil, m .. " ('" .. s .. "' nao devia aparecer)") end end

local script = coroutine.wrap(function()
  local function send(...) coroutine.yield({...}) end
  local function key(k) send("key", k) send("key_up", k) end
  local function typed(s) for c in s:gmatch(".") do send("char", c) end end
  local function chord(mod, k) send("key", mod) key(k) send("key_up", mod) end
  local function touch(s, dx)
    local x, y = find(MON, s)
    if not x then error("nao achei '" .. s .. "' no monitor:\n" .. screen(MON), 0) end
    send("monitor_touch", "right", x + (dx or 0), y)
  end

  send("nada")
  has("ab", "valor inicial") has("Dois \31", "select com seta") has("[ ]", "checkbox desmarcado")
  has("(\7)", "radio marcado") has("( )", "radio desmarcado") has("oi", "textarea") has("Nome", "placeholder")
  has("\149", "borda visivel")
  eq(MON.blink, false, "sem foco nao pisca")

  local function color(t, s) local x, y = find(t, s) return t.pal[tonumber(t.rows[y][2]:sub(x, x), 16) + 1] end
  eq(color(MON, "Nome") ~= color(MON, "ab"), true, "placeholder em outra cor")
  touch("Nome") typed("ze") eq(color(MON, "ze"), color(MON, "ab"), "digitado sai na cor normal, nao na do exemplo")
  key("backspace") key("backspace")

  touch("ab")
  eq(MON.blink, true, "foco pisca no monitor") eq(PC.blink, true, "foco pisca no computador")
  key("end")
  local blits = MON.blits
  send("char", "c")
  eq(MON.blits - blits <= 1, true, "digitar redesenha so o campo (" .. (MON.blits - blits) .. " linhas)")
  typed("d") has("abcd", "digitacao nas duas telas")
  local x = find(MON, "abcd")
  eq(MON.cx, x + 4, "cursor depois do texto")
  key("home") key("right") typed("X") has("aXbcd", "insere no meio")
  key("delete") has("aXcd", "delete") key("backspace") has("acd", "backspace")
  send("paste", "12\n3") has("a12 3cd", "colar sem quebra de linha")
  chord("leftCtrl", "u") has("digite aqui", "ctrl+u limpa e volta o placeholder")
  typed("caf\233 & x") has("caf\233 & x", "acentos")

  key("tab") typed("abc") has("***", "senha") hasnt("abc", "senha escondida")
  key("tab") typed(" ") has("[x]", "espaco marca o checkbox")
  typed(" ") has("[ ]", "desmarca") touch("Aceito") has("[x]", "label marca")
  touch("Bee")
  local rx, ry = find(MON, "Bee")
  eq(MON.rows[ry][1]:sub(rx - 4, rx - 2), "(\7)", "label marca o radio")
  eq(select(2, MON.rows[ry][1]:gsub("%(\7%)", "")), 1, "um radio por grupo")

  touch("Dois") has("Um", "lista aberta") has("Tres", "lista aberta")
  key("down") key("enter") has("Tres \31", "seta e enter escolhem") hasnt("Um", "lista fechada")
  touch("Tres") touch("Um") has("Um   \31", "toque escolhe") hasnt("Dois", "lista fechada")
  touch("Um") touch("Tres") has("Tres \31", "volta para Tres")
  eq(#log, 1, "nada enviado ate aqui")

  touch("oi") key("end") key("enter") typed("linha 2")
  local _, y1 = find(MON, "oi")
  local _, y2 = find(MON, "linha 2")
  eq(y2, y1 and y1 + 1, "textarea de varias linhas")
  key("up") typed("!") has("oi!", "seta para cima no textarea") key("backspace")

  key("tab") typed("abcdefghij") has("ghij", "rolagem horizontal") hasnt("abcdefghij", "cortado pela largura")
  key("home") has("abc", "home volta ao comeco")
  chord("leftShift", "tab") typed("?") has("oi?", "shift+tab volta ao campo anterior, com o cursor onde estava") key("backspace")

  touch("Ir")
  local r = log[#log]
  eq(r.method, "GET", "metodo GET")
  eq(r.path, "/get?h=x+y&q=caf%C3%A9+%26+x&s=abc&c=1&r=b&sel=3&t=oi%0D%0Alinha+2&longo=abcdefghij&go=Ir", "dados do GET")
  has("recebido /get", "resposta do GET")

  send("monitor_touch", "right", 2, 1)
  has("caf\233 & x", "voltar mantem o que foi digitado") has("Tres", "voltar mantem o select") has("[x]", "voltar mantem o checkbox")

  local n = #log
  touch("Salvar") eq(#log, n, "required vazio nao envia") has("Preencha", "avisa o campo obrigatorio")
  typed("Jo\227o") key("enter")
  eq(log[n + 1].method, "POST", "metodo POST")
  eq(log[n + 1].body, "nome=Jo%C3%A3o&b=ok", "corpo do POST (botao padrao no Enter)")
  eq(log[n + 1].headers["Content-Type"], "application/x-www-form-urlencoded", "tipo do POST")
  eq(log[n + 2].method .. " " .. log[n + 2].path, "GET /ok", "redireciona com GET")
  local c = log[n + 2].headers.Cookie or ""
  eq(c:find("sid=1", 1, true) ~= nil and c:find("t=2", 1, true) ~= nil, true, "cookies da sessao (" .. c .. ")")
  eq(PC.rows[1][1]:find("t.test/ok", 1, true) ~= nil, true, "barra com o endereco final")

  send("monitor_touch", "right", 6, 1)
  send("monitor_touch", "right", 2, 1)
  send("monitor_touch", "right", 4, 1)
  local posts = 0 for _, q in ipairs(log) do if q.method == "POST" then posts = posts + 1 end end
  eq(posts, 1, "recarregar, voltar e avancar nao reenviam o POST")

  -- digitar com o campo fora da tela rola de volta ate ele
  send("mouse_click", 1, 9, 1) typed("t.test/form") key("enter")
  touch("ab") key("end") typed("z") send("mouse_scroll", 1, 5, 5) send("mouse_scroll", 1, 5, 5) send("mouse_scroll", 1, 5, 5)
  hasnt("abz", "rolou para longe do campo")
  typed("y") has("abzy", "o campo volta para a tela")

  -- Tab sem foco entra no primeiro campo; a barra de endereco continua funcionando
  send("mouse_click", 1, 9, 1) typed("t.test/form") key("enter")
  key("tab") typed("z") has("abz", "tab foca o primeiro campo")
  send("mouse_click", 1, 9, 1) eq(PC.cy, 1, "barra de endereco tira o foco do campo: o cursor vai para ela") typed("home") key("enter")
  has("YouTube", "barra ainda navega")
  -- barra de endereco: mesma edicao dos campos
  local function bar() return PC.rows[1][1]:sub(8, PC.w - 2):gsub(" +$", "") end
  local function open() send("mouse_click", 1, 9, 1) end
  local function go(u) open() typed(u) key("enter") end
  go("t.test/form")
  open()
  eq(bar(), "t.test/form", "barra focada mostra o endereco") eq(PC.blink, true, "cursor na barra") eq(PC.cy, 1, "cursor na linha da barra")
  eq(PC.rows[1][3]:sub(8, 8) ~= PC.rows[1][3]:sub(1, 1), true, "endereco selecionado")
  typed("z") eq(bar(), "z", "digitar substitui a selecao") eq(PC.rows[1][3]:sub(8, 8), PC.rows[1][3]:sub(1, 1), "sem selecao")
  key("tab") eq(bar(), "t.test/form", "tab fecha a barra") eq(PC.blink, false, "sem cursor depois de fechar")
  open() key("right") typed("x") eq(bar(), "t.test/formx", "seta direita mantem o endereco")
  key("backspace") key("left") key("left") typed("-") eq(bar(), "t.test/fo-rm", "insere no meio")
  key("delete") eq(bar(), "t.test/fo-m", "delete")
  key("home") typed("w.") eq(bar(), "w.t.test/fo-m", "home") eq(PC.cx, 10, "cursor depois do que foi digitado")
  key("end") typed("!") eq(bar(), "w.t.test/fo-m!", "end")
  chord("leftCtrl", "u") eq(bar(), "", "ctrl+u")
  send("paste", "a.com/b\nc") eq(bar(), "a.com/b c", "colar")
  send("mouse_click", 1, 10, 1) typed("Z") eq(bar(), "a.Zcom/b c", "toque posiciona o cursor")
  chord("leftCtrl", "u") typed(("0123456789"):rep(5) .. "fim") eq(bar():sub(-3), "fim", "rolagem horizontal") eq(PC.cx <= PC.w - 2, true, "cursor visivel")
  key("home") eq(bar():sub(1, 5), "01234", "home volta ao comeco")
  open() key("tab")
  open() key("backspace") eq(bar(), "", "backspace apaga a selecao") key("tab")

  -- range, reset e fieldset desabilitado
  go("t.test/extra")
  local function last() return log[#log].path end
  local x, y = find(MON, "\140")
  send("monitor_touch", "right", x, y) key("right") key("right") key("right") key("left")
  touch("Ir") eq(last(), "/get?v=2&a=ini&s=x", "range por toque e setas; fieldset desabilitado fica de fora")
  go("t.test/extra")
  touch("trancado") eq(MON.blink, false, "campo desabilitado nao ganha foco") typed("q")
  eq(PC.rows[1][1]:find("q", 1, true) ~= nil, true, "a tecla vai para a barra") key("tab")
  touch("[x]") has("[x]", "checkbox desabilitado nao muda")
  x, y = find(MON, "\140") send("monitor_touch", "right", x, y)
  touch("ini") key("end") typed("abc") touch("marca", -4) touch("x \31") key("down") key("enter")
  has("iniabc", "mudou antes do reset") has("y \31", "select mudou")
  touch("Zerar") hasnt("iniabc", "reset volta o texto") has("[ ]", "reset desmarca") has("x \31", "reset volta o select")
  touch("Ir") eq(last(), "/get?v=5&a=ini&s=x", "reset volta todos os valores")
  DONE = true
end)
function IDLE() if DONE then return nil end return script() or nil end
assert(loadfile("/nexus/web.lua"))("https://t.test/form")
eq(DONE, true, "roteiro completo")
print(fails == 0 and "FORMS OK" or fails .. " falhas")
