-- player test against the real relay on 127.0.0.1:8791 (java -jar relay/build/nexus-relay.jar)
-- usage: luajit test/tv.lua play|mudo|mod|paginas|quedas|fim|fora|semrelay
dofile("test/sim_tv.lua")
fs={open=function() return {write=function() end,close=function() end} end}
local TVU="http://127.0.0.1:8791"
local mode=arg[1] or "play"
local function secs(t) local m,s=row(t,t.h):match("(%d+):(%d%d)/") return m and m*60+s end
local function say(...) print(("t=%.1f"):format(VT-1000),...) end
local function count(p) local n=0 for _,u in ipairs(REQ) do if u:find(p,1,true) then n=n+1 end end return n end
local function img() local r={} for y=2,MON.h-1 do r[#r+1]=table.concat(MON.rows[y] or {}) end return table.concat(r) end
local VID=arg[2] or "https://www.youtube.com/watch?v=R6MlUcmOul8" -- free film (Tears of Steel); arg[2] overrides
local a
if mode=="play" or mode=="mudo" or mode=="mod" then
  NOSPK=mode=="mudo"
  step(5,function() say(row(MON,1),"|",row(MON,24)) assert(secs(MON)>=4 and secs(MON)<=6,"time") assert(secs(PC)==secs(MON)) a=img() end)
  step(1,function() assert(img()~=a,"image stuck") shot(MON,"tv_mon") shot(PC,"tv_pc")
    if not NOSPK then say("sound heard",SPK.heard-math.max(0,SPK.fin-VT)) assert(math.abs(SPK.heard-math.max(0,SPK.fin-VT)-secs(MON))<1.5) end
    Q[#Q+1]={"monitor_touch","right",10,10} end)
  step(0.3,function() a=img() say(row(MON,24)) assert(row(MON,24):find("pausado")) end)
  step(4,function() assert(img()==a,"moved while paused") assert(secs(MON)<=7) assert(SPK.fin<=VT) Q[#Q+1]={"key","space",false} end)
  step(3,function() say(row(MON,24)) assert(secs(MON)>=8 and secs(MON)<=10) if not NOSPK then local h=SPK.heard-math.max(0,SPK.fin-VT) say("sound heard",h) assert(math.abs(h-secs(MON))<1.5) end
    Q[#Q+1]={"key","right",false} end)
  step(3,function() say(row(MON,24)) assert(secs(MON)>=20 and secs(MON)<=23) Q[#Q+1]={"monitor_touch","right",6,24} end)
  step(3,function() say(row(MON,24)) assert(secs(MON)>=12 and secs(MON)<=18) HOLD=true end)
  step(9,function() say(row(MON,24),"held",#HELD) assert(row(MON,24):find("carregando")) a=secs(MON) end)
  step(2,function() assert(secs(MON)==a,"clock moved without a chunk") release() end)
  step(3,function() say(row(MON,24)) assert(secs(MON)>=a+2 and secs(MON)<=a+4,"re-anchor") assert(not row(MON,24):find("carregando"))
    Q[#Q+1]={"monitor_touch","right",2,1} end)
  step(2,function() say(row(PC,1)) assert(row(MON,1):find("< > R"),"did not come back") assert(SPK.fin<=VT) assert(count("/close/")==3,"close "..count("/close/")) shot(MON,"tv_volta")
    say("opens",count("/open?"),"chunks",count("/c/"),"plays",SPK.plays) print("TV OK "..mode) end)
  if mode=="mod" then mock_mod(TVU) open_app(nil,VID) else open_app(TVU,VID) end
elseif mode=="semrelay" then
  step(8,function() local all="" for y=1,PC.h do all=all..row(PC,y).."\n" end print(all) shot(MON,"tv_capa") shot(PC,"tv_capapc")
    assert(all:find("nexus-relay.jar",1,true),"no warning") assert(#REQ==0) Q[#Q+1]={"mouse_click",1,2,1} end)
  step(1,function() print("SEM RELAY OK") end)
  open_app(nil,arg[2] or VID)
elseif mode=="paginas" then
  step(3,function() say(row(PC,19)) shot(MON,"tv_home") shot(PC,"tv_homepc") Q[#Q+1]={"mouse_click",1,25,2} end)
  step(1,function() say(row(PC,1)) assert(row(PC,1):find("^yt "),"search bar: "..row(PC,1).." | "..row(PC,2).." | "..row(PC,3))
    for c in ("big buck bunny"):gmatch(".") do Q[#Q+1]={"char",c} end Q[#Q+1]={"key","enter"} end)
  step(3,function() say(row(PC,1)) say(row(PC,19)) shot(MON,"tv_busca") print("PAGINAS OK") end)
  open_app(TVU,"youtube.com")
elseif mode=="quedas" then
  step(4,function() local id for _,u in ipairs(REQ) do id=u:match("/c/(%x+)/") or id end
    os.execute("curl -s -o /dev/null "..TVU.."/close/"..id) say("session dropped") end)
  step(8,function() say(row(MON,24),"opens",count("/open?")) assert(count("/open?")==2 and secs(MON)>=8,"did not reopen")
    MON=nil MONS.right=nil Q[#Q+1]={"peripheral_detach","right"} end)
  step(3,function() say(row(PC,19),"opens",count("/open?")) assert(count("/open?")==3 and secs(PC)>=11,"no monitor") print("QUEDAS OK") end)
  open_app(TVU,VID)
elseif mode=="fim" then
  local t={w=36,h=24,t=MON,touch="right"}
  step(5,function() say(row(MON,24)) assert(row(MON,24):find("fim"),"no end") Q[#Q+1]={"key","space",false} end)
  step(3,function() say(row(MON,24)) assert(secs(MON)<=4,"did not restart") Q[#Q+1]={"key","backspace",false} end)
  step(1,function() end)
  local co=coroutine.create(function() local tv=assert(loadfile("src/nexus/tv.lua"))() settings.get=function(k) if k=="nexus.lang" then return "pt" end return TVU end tv.play({relay=tv.find(),id="eRsGyueVLvQ",t=50,views=function() return {t} end,detect=function() end,decode=function(x) return x end}) print("FIM OK, left") end)
  local e={}
  while coroutine.status(co)~="dead" do assert(coroutine.resume(co,unpack(e))) if coroutine.status(co)=="dead" then break end e=table.remove(Q,1) or IDLE() if not e then break end end
else
  step(3,function() for y=8,11 do print(row(PC,y)) end assert((row(PC,9)..row(PC,10)):find("fora do ar"),"no warning") Q[#Q+1]={"mouse_click",1,2,1} end)
  step(1,function() assert(row(PC,1):find("< > R"),"did not come back")
  print("FORA OK") end)
  step(0.1,function() end)
  open_app("http://127.0.0.1:1",VID)
  -- player with the service down: message on screen
end
