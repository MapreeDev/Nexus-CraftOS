NEXUS_DIR = "src/nexus"
jit.off() colors=setmetatable({},{__index=function(t,k) return k end}) http={} os.queueEvent=function() end os.pullEvent=function() end
package.path=package.path
local W=dofile("src/nexus/webnet.lua") local E=assert(loadfile((os.getenv("ENG") or "src/nexus/engine").."/init.lua"))(os.getenv("ENG") or "src/nexus/engine")
local base,cols=arg[2],tonumber(arg[3])
local function cached(u) for _,n in ipairs{"test/cache/"..u:gsub("[^%w]","_"):sub(-90),"test/cache/g_"..u:gsub("[^%w]","_"):sub(-100)} do local f=io.open(n,"rb") if f then local s=f:read("*a") f:close() return W.decode(s) end end io.stderr:write("no cache: "..u.."\n") return "" end
local html=io.open(arg[1],"rb"):read("*a")
local cur,t,acc=nil,os.clock(),{} local ord={}
local function st(s) local n=os.clock() if cur then if not acc[cur] then ord[#ord+1]=cur end acc[cur]=(acc[cur] or 0)+n-t end cur=s t=os.clock() end
st("utf8") local d=W.decode(html)
local ticks=0
local p=E.parse{html=d,entities=W.entities,status=st,tick=function() ticks=ticks+1 end,load=function(hs) local o={} for _,h in ipairs(hs) do local u=W.resolve(base,h) o[h]=u and cached(u) or "" end return o end}
local pg=E.render(p,{cols=cols,rows=36,status=st,tick=function() ticks=ticks+1 end}) st("pintura")
local s=E.strip(pg,1,math.min(pg.h,54),function() end,1,36) st("fim")
for _,k in ipairs(ord) do io.write(("%s %.0fms | "):format(k,acc[k]*1000)) end print(("h=%d regras=%d ticks=%d"):format(pg.h,pg.rules,ticks))
if os.getenv("DUMP") then local f=io.open(os.getenv("DUMP"),"wb") local s=E.strip(pg,1,pg.h,function() end) for y=1,pg.h do f:write(s.text[y],s.fg[y],s.bg[y],"\n") end f:close() end
