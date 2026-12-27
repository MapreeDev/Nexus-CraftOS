local real=io.open
-- o CC tem bit32; o luajit so tem bit
if not bit32 then
  local ok, b = pcall(require, "bit")
  if ok then
    bit32 = {}
    for _, k in ipairs{"band", "bor", "bxor", "bnot", "lshift", "rshift", "arshift", "ror"} do bit32[k == "ror" and "rrotate" or k] = function(...) return b[k](...) % 4294967296 end end
  end
end
unpack=table.unpack or unpack table.unpack=unpack
colors=setmetatable({black=32768,white=1},{__index=function() return 1 end})
keys=setmetatable({},{__index=function(t,k) return k end})
Q={} local function q(...) Q[#Q+1]={...} end
local clk=os.clock
local event=dofile("test/event.lua") os.queueEvent=function(...) q(event(...)) end os.epoch=function() return clk()*1000 end os.startTimer=function() q("timer",#Q+9000) return Q[#Q][2] end os.cancelTimer=function() end
os.pullEvent=function(f) while true do local e={coroutine.yield()} if e[1]=="terminate" then error("Terminated",0) end if not f or e[1]==f then return unpack(e) end end end
sleep=function() end
local function mk(w,h) local t={rows={},pal={},cx=1,cy=1} t.getSize=function() return t.w,t.h end t.w,t.h=w,h
  t.setCursorPos=function(x,y) t.cx,t.cy=x,y end t.blit=function(a,b,c) assert(#a==#b and #b==#c,"blit "..#a.." "..#b.." "..#c) t.blits=(t.blits or 0)+1
    -- como no jogo: escreve so a partir do cursor e corta o que passa da tela
    local old=t.rows[t.cy] or {(" "):rep(t.w),("0"):rep(t.w),("f"):rep(t.w)} local r={}
    for i,s in ipairs{a,b,c} do local x=t.cx if x<1 then s=s:sub(2-x) x=1 end r[i]=(old[i]:sub(1,x-1)..s..old[i]:sub(x+#s)):sub(1,t.w) end
    t.rows[t.cy]=r end
  t.setPaletteColour=function(c,v) t.pal[math.floor(math.log(c)/math.log(2)+0.5)+1]=v end
  t.setTextScale=function() end t.setCursorBlink=function(x) t.blink=x end t.setBackgroundColor=function() end t.setTextColor=function() end t.clear=function() end return t end
PC,MON=mk(51,19),mk(36,24)
MONS={right=MON}
disk={getMountPath=function() end}
term={current=function() return PC end,nativePaletteColour=function() return 0 end}
peripheral={getNames=function() local r={} for k in pairs(MONS) do r[#r+1]=k end return r end,hasType=function() return true end,wrap=function(n) return MONS[n] end}
parallel={waitForAny=function(...) local cs={} for i,f in ipairs{...} do cs[i]=coroutine.create(f) end
  local function step(e) for _,c in ipairs(cs) do local ok,er=coroutine.resume(c,unpack(e)) if not ok then error(er,0) end if coroutine.status(c)=="dead" then return true end end end
  if step({}) then return end
  while true do local e=table.remove(Q,1) if not e then e=IDLE() if not e then return end end if step(e) then return end end end}
http={checkURL=function() return true end,get=function(o)
  local u=o.url local c="test/cache/g_"..u:gsub("[^%w]","_"):sub(-100) local f=real(c,"rb")
  if not f then os.execute("mkdir -p test/cache; curl -sSL -m 20 -A '"..o.headers["User-Agent"].."' -H 'Accept-Language: pt-BR' -D '"..c..".h' -o '"..c.."' -- '"..u:gsub("'","%%27").."' 2>/dev/null") f=real(c,"rb") end
  if not f then return nil,"Unknown host" end local b=f:read("*a") f:close()
  local hf=real(c..".h") local h=hf and hf:read("*a") or "" if hf then hf:close() end local ct,code="text/html",200
  for l in h:gmatch("[^\r\n]+") do code=l:match("^HTTP/%S+ (%d+)") or code ct=l:match("^[cC]ontent%-[tT]ype: (.*)") or ct end
  return {getResponseHeaders=function() return {["Content-Type"]=ct} end,readAll=function() return b end,getResponseCode=function() return tonumber(code) end,close=function() end} end}
local lf,df=loadfile,dofile
loadfile=function(p,...) return lf((p:gsub("^/nexus","src/nexus")),...) end
dofile=function(p) return assert(loadfile(p))() end
function shot(t,name) name="test/out/"..name local f=real(name..".bin","wb") f:write(t.w," ",t.h," ") for i=1,16 do f:write(("%06x "):format(t.pal[i] or 0)) end f:write("\n")
  for y=1,t.h do local r=t.rows[y] or {(" "):rep(t.w),("0"):rep(t.w),("0"):rep(t.w)} f:write(r[1],r[2],r[3]) end f:close()
  os.execute("python3 -I test/png.py "..name..".bin "..name..".png 0 999") end

http.request=function(o) local r=http.get(o) if r and r.getResponseCode()<400 then q("http_success",o.url,r) else q("http_failure",o.url,"erro") end return true end
-- the screens are checked in Portuguese; a test that sets nexus.lang gets what it set
local prefs={["nexus.lang"]="pt"}
settings={get=function(k,d) if prefs[k]==nil then return d end return prefs[k] end,
  set=function(k,v) prefs[k]=v end,save=function() return true end}
PLAT=1
fs=fs or {exists=function() return false end,open=function() return {write=function(s) NOTES=s end,close=function() end} end}
