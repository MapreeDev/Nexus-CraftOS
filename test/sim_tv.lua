local real=io.open
unpack=table.unpack or unpack table.unpack=unpack
colors=setmetatable({black=32768,white=1},{__index=function() return 1 end})
keys=setmetatable({},{__index=function(t,k) return k end})
Q={} local function q(...) Q[#Q+1]={...} end
local clk=os.clock
local event=dofile("test/event.lua") os.queueEvent=function(...) q(event(...)) end os.epoch=function() return clk()*1000 end os.startTimer=function() q("timer",#Q+9000) return Q[#Q][2] end os.cancelTimer=function() end
os.pullEvent=function(f) while true do local e={coroutine.yield()} if e[1]=="terminate" then error("Terminated",0) end if not f or e[1]==f then return unpack(e) end end end
sleep=function() end
local function mk(w,h) local t={rows={},pal={},cx=1,cy=1} t.getSize=function() return t.w,t.h end t.w,t.h=w,h
  t.setCursorPos=function(x,y) t.cx,t.cy=x,y end t.blit=function(a,b,c) assert(#a==#b and #b==#c,"blit "..#a.." "..#b.." "..#c) t.rows[t.cy]={a,b,c} end
  t.setPaletteColour=function(c,v) t.pal[math.floor(math.log(c)/math.log(2)+0.5)+1]=v end
  t.setTextScale=function() end t.setCursorBlink=function() end t.setBackgroundColor=function() end t.setTextColor=function() end t.clear=function() end return t end
PC,MON=mk(51,19),mk(36,24)
MONS={right=MON}
term={current=function() return PC end,nativePaletteColour=function() return 0 end}
peripheral={getNames=function() local r={} for k in pairs(MONS) do r[#r+1]=k end return r end,hasType=function() return true end,wrap=function(n) return MONS[n] end}
parallel={waitForAny=function(...) local cs={} for i,f in ipairs{...} do cs[i]=coroutine.create(f) end
  local function step(e) for _,c in ipairs(cs) do local ok,er=coroutine.resume(c,unpack(e)) if not ok then error(er,0) end if coroutine.status(c)=="dead" then return true end end end
  if step({}) then return end
  while true do local e=table.remove(Q,1) if not e then e=IDLE() if not e then return end end if step(e) then return end end end}
http={checkURL=function() return true end,get=function(o)
  local u=o.url local c="test/cache/g_"..u:gsub("[^%w]","_"):sub(-100) local f=real(c,"rb")
  if not f then os.execute("mkdir -p test/cache; curl -sSL -m 20 -A '"..((o.headers or {})["User-Agent"] or "teste").."' -H 'Accept-Language: pt-BR' -D '"..c..".h' -o '"..c.."' -- '"..u:gsub("'","%%27").."' 2>/dev/null") f=real(c,"rb") end
  if not f then return nil,"Unknown host" end local b=f:read("*a") f:close()
  local hf=real(c..".h") local h=hf and hf:read("*a") or "" if hf then hf:close() end local ct,code="text/html",200
  for l in h:gmatch("[^\r\n]+") do code=l:match("^HTTP/%S+ (%d+)") or code ct=l:match("^[cC]ontent%-[tT]ype: (.*)") or ct end
  return {getResponseHeaders=function() return {["Content-Type"]=ct} end,readAll=function() return b end,getResponseCode=function() return tonumber(code) end,close=function() end} end}
local lf,df=loadfile,dofile
loadfile=function(p) return lf((p:gsub("^/nexus","src/nexus"))) end
dofile=function(p) return assert(loadfile(p))() end
function shot(t,name) name="test/out/"..name local f=real(name..".bin","wb") f:write(t.w," ",t.h," ") for i=1,16 do f:write(("%06x "):format(t.pal[i] or 0)) end f:write("\n")
  for y=1,t.h do local r=t.rows[y] or {(" "):rep(t.w),("0"):rep(t.w),("0"):rep(t.w)} f:write(r[1],r[2],r[3]) end f:close()
  os.execute("python3 -I test/png.py "..name..".bin "..name..".png 0 999") end

http.request=function(o) local r=http.get(o) if r and r.getResponseCode()<400 then q("http_success",o.url,r) else q("http_failure",o.url,"erro") end return true end
settings={get=function(k,d) if k=="nexus.lang" then return "pt" end return d end}
PLAT=1
fs=fs or {open=function() return {write=function(s) NOTES=s end,close=function() end} end}

VT=1000 local timers,nt={},0
os.epoch=function() return VT*1000 end
os.startTimer=function(d) nt=nt+1 timers[nt]=VT+d return nt end os.cancelTimer=function(i) timers[i]=nil end
SPK={fin=0,heard=0,plays=0,stops=0}
local function left() return math.max(0,SPK.fin-VT) end
local spk={playAudio=function(b) assert(#b<=131072 and #b>0) if left()>1.0001 then SPK.wait=true return false end
    SPK.fin=math.max(SPK.fin,VT)+#b/48000 SPK.heard=SPK.heard+#b/48000 SPK.plays=SPK.plays+1 return true end,
  stop=function() SPK.heard=SPK.heard-left() SPK.fin=VT SPK.wait=false SPK.stops=SPK.stops+1 end}
peripheral={getNames=function() local r={} for k in pairs(MONS) do r[#r+1]=k end if not NOSPK then r[#r+1]="spk" end return r end,
  hasType=function(n,k) if k=="speaker" then return n=="spk" end return n~="spk" end,
  wrap=function(n) if n=="spk" then return spk end return MONS[n] end}
package.preload["cc.audio.dfpwm"]=function() return {make_decoder=function() return function(s) assert(#s<=6000) local t={} for i=1,#s*8 do t[i]=0 end return t end end} end
REQ,HELD={},{}
local function fetch(u,mod,body)
  local data=""
  if body then local f=real("sv.body","wb") f:write(body) f:close() data=" --data-binary @sv.body -H 'Content-Type: application/octet-stream'" end
  local p=io.popen("curl -s -m 60 -o sv.tmp -w '%{http_code}'"..data.." '"..u.."'") local code=tonumber(p:read("*a")) p:close() os.remove("sv.body")
  if not code or code==0 then return q("http_failure",u,"Could not connect") end
  local f=io.open("sv.tmp","rb") local b=f and f:read("*a") or "" if f then f:close() end os.remove("sv.tmp")
  local r={readAll=function() return b end,close=function() end,getResponseCode=function() return code end,getResponseHeaders=function() return {["Content-Type"]=b:sub(1,9)=="<!doctype" and "text/html" or "text/plain"} end}
  if mod then q("nexus_relay_response",mod,code,b) elseif code<400 then q("http_success",u,r) else q("http_failure",u,"HTTP "..code,r) end
end
local webget,webreq=http.get,http.request
local function local_(u) return u:find("http://127.0.0.1",1,true)==1 end
http.request=function(o) if not local_(o.url) then return webreq(o) end
  REQ[#REQ+1]=o.url if HOLD and o.url:find("/c/") then HELD[#HELD+1]=o else fetch(o.url,o.mod,o.body) end return true end
function release() HOLD=false for _,o in ipairs(HELD) do fetch(o.url,o.mod) end HELD={} end
-- o global do mod, atendido pelo servico HTTP do teste
function mock_mod(base) local n=0 nexus_relay={request=function(path) n=n+1 http.request({url=base..path,mod=n}) return n end} end
textutils={unserialiseJSON=function(s) return {title=s:match('"title":"(.-)"')} end}
http.get=function(o) if not local_(o.url) then return webget(o) end
  fetch(o.url) local e=table.remove(Q) if e[1]=="http_success" then return e[3] end if e[4] then return nil,e[3],e[4] end return nil,e[3] end
STEPS={}
function step(d,fn) STEPS[#STEPS+1]={d=d,fn=fn} end
local due
function IDLE()
  while true do
    local st=STEPS[1] if not st then return nil end
    due=due or VT+st.d
    local best,at=nil,due
    for i,t in pairs(timers) do if t<at then best,at=i,t end end
    if SPK.wait and SPK.fin-1<at then SPK.wait=false VT=math.max(VT,SPK.fin-1) return {"speaker_audio_empty","spk"} end
    VT=math.max(VT,at)
    if best then timers[best]=nil return {"timer",best} end
    table.remove(STEPS,1) due=nil st.fn()
    if #Q>0 then return table.remove(Q,1) end
  end
end
function row(t,y) return t.rows[y] and t.rows[y][1] or "" end
function open_app(tvurl,arg)
  local f=io.open("src/nexus/web.lua","rb") local src=f:read("*a") f:close()
  settings.get=function(k) if k=="nexus.lang" then return "pt" end return tvurl end
  assert(load(src,"@web.lua"))(arg)
end
