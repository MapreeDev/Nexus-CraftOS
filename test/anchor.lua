-- links with #, history, scrolling by script, and a link the script held without doing anything
if jit then jit.off() end
local JS = arg and arg[1]
if not JS then
  for _, m in ipairs{"sem", "com"} do
    local r = os.execute((arg and arg[-1] or "luajit") .. " test/anchor.lua " .. m)
    if r ~= 0 and r ~= true then print("falhou: " .. m .. " JavaScript") os.exit(1) end
  end
  print("ANCHOR OK") return
end
dofile("test/sim.lua")
local function block(id, word) return ('<div style="height:600px">.</div><h3 %s>%s</h3>'):format(id, word) end
local page = "<title>t</title><p>INICIO</p><p><a href='#b'>irb</a></p><p><a href='#sec%C3%A3o'>ira</a></p><p><a href='/outra#c'>irc</a></p><p><a href='/doc#b'>mesma</a></p>"
  .. (JS == "com" and [[<p id=go>rolar</p><p id=push>empurrar</p><p><a id=dead href="/outra">morto</a></p><p><a id=live href="/outra">vivo</a></p><p id=log>log</p>
<script>var L=[],log=function(x){L.push(x);document.getElementById('log').textContent='log '+L.join()}
addEventListener('hashchange',function(){log('h'+location.hash)})
addEventListener('popstate',function(e){if(e.state)log('p'+e.state.n)})
document.getElementById('go').onclick=function(){document.querySelector('#c').scrollIntoView();setTimeout(function(){window.Y=scrollY;},5)}
document.getElementById('push').onclick=function(){history.replaceState({n:1},'');history.pushState({n:2},'','/doc?p=2');log('push'+location.search)}
document.getElementById('dead').onclick=function(e){e.preventDefault()}
document.getElementById('live').onclick=function(e){e.preventDefault();log('vivo')}</script>]] or "")
  .. block("id=b", "ALVOB") .. block('id="se\195\167\195\163o" id=x', "nada") .. "<a name='sec\195\163o'></a><h3>ALVOA</h3>" .. block("id=c", "ALVOC") .. '<div style="height:900px">.</div>'
local asked = {}
http.get = function(o)
  asked[#asked + 1] = o.url
  local b = o.url:find("outra", 1, true) and page:gsub("INICIO", "OUTRA") or page
  return {getResponseHeaders = function() return {["Content-Type"] = "text/html; charset=utf-8"} end, readAll = function() return b end, getResponseCode = function() return 200 end, close = function() end}
end
-- real timers: they expire at the set time
local timers, id = {}, 0
os.startTimer = function(s) id = id + 1 timers[id] = os.clock() + s / 10 return id end
os.cancelTimer = function(i) timers[i] = nil end
MON = nil MONS.right = nil PC.w, PC.h = 50, 26
local function find(word) for y = 1, PC.h do local x = PC.rows[y] and PC.rows[y][1]:find(word, 1, true) if x then return x, y end end end
local function screen() local t = {} for y = 1, PC.h do t[y] = PC.rows[y] and PC.rows[y][1] or "" end return table.concat(t, "\n") end
local function tap(word) local x, y = find(word) assert(x, "falhou: sem " .. word .. "\n" .. screen()) Q[#Q + 1] = {"mouse_click", 1, x, y} end
local function top(word) local _, y = find(word) assert(y and y <= 4, "falhou: " .. word .. " nao foi ao topo\n" .. screen()) end
local function see(word) assert(find(word), "falhou: devia ver " .. word .. "\n" .. screen()) end
local function back() Q[#Q + 1] = {"mouse_click", 1, 2, 1} end
local function bar(w) assert(PC.rows[1][1]:find(w, 1, true), "falhou: barra " .. PC.rows[1][1]) end
local n0
local steps = {
  function() see("INICIO") n0 = #asked tap("irb") end,
  function() top("ALVOB") bar("#b") assert(#asked == n0, "falhou: baixou de novo") back() end,
  function() see("INICIO") assert(#asked == n0, "falhou: voltar baixou de novo") tap("ira") end,
  function() top("ALVOA") back() end,
  function() tap("mesma") end,
  function() top("ALVOB") assert(#asked == n0, "falhou: mesma pagina baixou de novo") back() end,
}
if JS == "com" then
  for _, f in ipairs{
    function() see("log h#b,h,h#sec") tap("rolar") end,
    function() top("ALVOC") assert(not PC.rows[1][1]:find("#c", 1, true)) Q[#Q + 1] = {"key", "home"} end,
    function() tap("empurrar") end,
    function() bar("/doc?p=2") see("push?p=2") back() end,
    function() see("p1") assert(not PC.rows[1][1]:find("p=2", 1, true), "falhou: endereco nao voltou") assert(#asked == n0, "falhou: pushState baixou de novo") tap("vivo") end,
    function() see("vivo") end,
    function() see("INICIO") tap("morto") end, -- the script held the click and nothing happened: the browser follows the link
    function() end,
    function() see("OUTRA") back() end,
  } do steps[#steps + 1] = f end
end
steps[#steps + 1] = function() see("INICIO") tap("irc") end
steps[#steps + 1] = function() top("ALVOC") bar("outra#c") end
local n, t0 = 0, os.clock()
function IDLE()
  for i, t in pairs(timers) do if os.clock() >= t then timers[i] = nil return {"timer", i} end end
  if #Q > 0 then return table.remove(Q, 1) end
  if os.clock() - t0 < 0.3 then return {"nada"} end
  n, t0 = n + 1, os.clock()
  if not steps[n] then return nil end
  local ok, e = pcall(steps[n]) if not ok then error("passo " .. n .. ": " .. tostring(e), 0) end
  return table.remove(Q, 1) or {"nada"}
end
assert(loadfile("/nexus/web.lua"))("https://t.test/doc")
assert(n > #steps, "falhou: parou cedo no passo " .. n)
print("ANCHOR " .. JS .. " ok")
