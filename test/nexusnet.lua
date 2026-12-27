-- NexusNet: several simulated computers, with dropouts, conflicts, updates and install
local function file(p) local f=assert(io.open(p,"rb")) local s=f:read("*a"):gsub("\r\n","\n") f:close() return s end
local SRC,INSTALL,WEB=file("nexusnet/nexusnet.lua"),file("nexusnet/install.lua"),nil
table.unpack=table.unpack or unpack table.pack=table.pack or function(...) return {n=select("#",...),...} end
if not pcall(load,"return 1") then local l=load load=function(s,n,m,e) local f,x=loadstring(s,n) if f and e then setfenv(f,e) end return f,x end end
local now, pcs, hosts, failWrite = 0, {}, {}, false
local function ser(v) if type(v)=="table" then local o={} for k,x in pairs(v) do o[#o+1]="["..ser(k).."]="..ser(x) end return "{"..table.concat(o,",").."}" end
  assert(type(v)~="function","cannot serialize function") return type(v)=="string" and string.format("%q",v) or tostring(v) end
local function copy(v) return load("return "..ser(v))() end
local function pc(id, files) local p={id=id,files=files or {},out={},q={},modem=true} pcs[id]=p return p end
local function start(p, src, answers, ...)
  local e=setmetatable({},{__index=_G}) e._ENV=e -- LuaJIT has no _ENV; CraftOS does
  e.print=function(...) p.out[#p.out+1]=table.concat({...}," ") end; e.write=function() end
  e.read=function() return table.remove(answers or {},1) or "" end
  e.settings={get=function() end}
  e.os={clock=function() return now end,getComputerID=function() return p.id end,getComputerLabel=function() end}
  e.peripheral={getNames=function() return p.modem and {"left"} or {} end,getType=function() return "modem" end}
  e.textutils={serialize=ser,unserialize=function(t) local f=load("return "..t) return f and f() end}
  local F=p.files
  p.dirs=p.dirs or {}; p.mod=p.mod or {}; local D=p.dirs
  local function mk(x) while x and x~="" do D[x]=true x=x:match("^(.+)/[^/]*$") end end
  local function under(x) local o={} for k in pairs(F) do if k:sub(1,#x+1)==x.."/" then o[#o+1]=k end end return o end
  local function norm(x) x=x:gsub("/+","/") if #x>1 then x=x:gsub("/$","") end return x end
  local tick=0
  local function put(x,b) F[x]=b mt=(mt or 0)+1 p.mod[x]=mt mk(x:match("^(.+)/[^/]*$")) end p.put=put
  e.fs={exists=function(x) return F[x]~=nil or D[x]==true end,isDir=function(x) return D[norm(x)]==true end,makeDir=mk,
    delete=function(x) F[x]=nil for _,k in ipairs(under(x)) do F[k]=nil end D[x]=nil end,
    move=function(a,b) assert(F[b]==nil and F[a]) put(b,F[a]) F[a]=nil end,copy=function(a,b) assert(F[b]==nil and F[a]) if p.full then error("Out of space",0) end put(b,F[a]) end,
    getSize=function(x) return #F[x] end,attributes=function(x) return {modified=p.mod[x],size=#F[x]} end,
    combine=function(a,b) local o={} for q in (a.."/"..b):gmatch("[^/]+") do if q==".." then if #o>0 and o[#o]~=".." then o[#o]=nil else o[#o+1]=q end elseif q~="." then o[#o+1]=q end end return table.concat(o,"/") end,
    list=function(x) x=norm(x) assert(D[x],"not a folder "..x) local seen,o={},{} local function add(k) if k:sub(1,#x+1)==x.."/" then local n=k:sub(#x+2):match("^[^/]+") if n and not seen[n] then seen[n]=true o[#o+1]=n end end end for k in pairs(F) do add(k) end for k in pairs(D) do add(k) end return o end,
    open=function(x,m) if m:sub(1,1)=="r" then return {readAll=function() return F[x] end,close=function() end} end
      if failWrite then return nil,"disco cheio" end
      local b=m=="a" and F[x] or "" return {write=function(t) if p.full then error("Out of space",0) end b=b..t end,close=function() put(x,b) end} end}
  e.sleep=function(n) local t=now+n repeat p.dead=t local ev=coroutine.yield() if ev=="TERM" then error("Terminated",0) end until now>=t end
  local args={...}
  e.shell={getRunningProgram=function() return p.prog or "nexusnet.lua" end,run=function(...) p.shell=table.concat({...}," ") p.runs=p.runs or {} p.runs[#p.runs+1]=p.shell if p.noblock and not (p.once and p.shell=="shell") then return true end while true do p.dead=nil coroutine.yield() end end}
  e.os.reboot=function() p.rebooted=true end
  e.http={get=function() local t=WEB if not t then return nil,"404" end return {readAll=function() return t end,close=function() end} end}
  e.peripheral.call=function(name) return "disk" end
  e.peripheral.getNames=function() local o={} if p.modem then o[1]="left" end if p.drive then o[#o+1]="right" end return o end
  e.peripheral.getType=function(x) return x=="right" and "drive" or "modem" end
  e.fs.getDir=function(x) return x:match("^/?(.+)/[^/]*$") or "" end
  if not F["/"..(p.prog or "nexusnet.lua")] then put("/"..(p.prog or "nexusnet.lua"),src) end
  e.parallel={waitForAny=function(...) local cs={} for i,f in ipairs{...} do cs[i]={co=coroutine.create(f),dead=now} end
    local ev={} while true do
      for _,c in ipairs(cs) do if ev[1]~=nil or (c.dead and c.dead<=now) then p.dead=nil
        local ok,err=coroutine.resume(c.co,table.unpack(ev)) if not ok then error(err,0) end c.dead=p.dead if coroutine.status(c.co)=="dead" then return end end end
      local m for _,c in ipairs(cs) do if c.dead and (not m or c.dead<m) then m=c.dead end end
      p.dead=m ev={coroutine.yield()} end end}
  e.rednet={open=function() end,unhost=function() end,host=function(_,n) if hosts[n] and hosts[n]~=p.id then error("Hostname in use") end hosts[n]=p.id end,lookup=function(_,n) return hosts[n] end,
    send=function(id,m,pr) if pcs[id] and pcs[id].co then local q=pcs[id].q q[#q+1]={p.id,copy(m),pr} end return true end,
    receive=function(_,t) p.dead=t and now+t or nil local a,b,c=coroutine.yield() if a=="TERM" then error("Terminated",0) end return a,b,c end}
  local f=assert(load(src,"@nexusnet","t",e)); local a={...}
  p.q={}; p.out={}; p.err=nil; p.dead=nil
  p.co=coroutine.create(function() p.ret=table.pack(f(table.unpack(a))) if p.after then p.after(p.ret[1]) end end)
  local ok,err=coroutine.resume(p.co) if not ok then p.err=err p.co=nil elseif coroutine.status(p.co)=="dead" then p.co=nil end
end
local function run(limit) limit=now+(limit or 10)
  while true do local did=false
    for _,p in pairs(pcs) do if p.co then local m=table.remove(p.q,1) local ok,err=true
      if m then did=true ok,err=coroutine.resume(p.co,table.unpack(m)) elseif p.dead and now>=p.dead then did=true p.dead=nil ok,err=coroutine.resume(p.co) end
      if not ok then p.err=err p.co=nil elseif coroutine.status(p.co)=="dead" then p.co=nil end end end
    if not did then local n for _,p in pairs(pcs) do if p.co and p.dead and (not n or p.dead<n) then n=p.dead end end
      if not n or n>limit then now=limit return end now=n end end end
local mt=0 local n=0 local function eq(a,b,w) n=n+1 if a~=b then print("FAILED "..w..": "..tostring(a):sub(1,80)) error(w..": expected "..tostring(b).." got "..tostring(a),2) end end
local function cli(p,...) start(p,SRC,nil,...) run(6) return table.concat(p.out,"|"),p.err end
local function cfg(name,pass) return {["/nexusnet.cfg"]=ser{network="casa",name=name,pass=pass or "x"}} end

local srv,a,b,bad=pc(1,cfg"srv"),pc(2,cfg"a"),pc(3,cfg"b"),pc(4,cfg("mau","errada"))
start(srv,SRC,nil,"server") eq(srv.err,nil,"server")
eq(cli(a,"set","porta","aberta","agora"),"OK","set")
eq(cli(b,"get","porta"),"aberta agora","get")
eq(cli(b,"get","nada"),"(n\227o existe)","get empty")
eq(select(2,cli(bad,"get","porta")),"senha errada","password")
eq(cli(a,"keys"),"porta","keys")
-- huge name and operation (even without the password) do not fill the screen or the LAB log
cli(pc(9,cfg(string.rep("n",5000),"errada")),string.rep("k",1),"x")
start(pcs[9],SRC,nil,"set",string.rep("k",5000),"v") run(6)
assert(#srv.out[#srv.out]<200,"line of "..#srv.out[#srv.out].." bytes") n=n+1 pcs[9]=nil
start(b,SRC,nil,"listen") run(200)
eq(cli(a,"send","b","oi"),"Enviado para 1","send")
eq(b.out[2],"<a> oi","listen after 200s")
eq(cli(a,"send","todos","ola"),"Enviado para 1","todos") eq(b.out[3],"<a> ola","all received")
assert(select(2,cli(a,"send","zz","oi")):find("ningu\233m ouvindo")) n=n+1
failWrite=true assert(select(2,cli(a,"set","porta","x")):find("disco cheio")) failWrite=false
eq(cli(a,"get","porta"),"aberta agora","rollback")
assert(srv.co) -- restart
hosts={} srv.co=nil eq(select(2,cli(a,"get","porta")),"LAB n\227o encontrado (rede 'casa')","no server")
start(srv,SRC,nil,"server") eq(cli(a,"get","porta"),"aberta agora","persistence")
srv.co=nil eq(select(2,cli(a,"get","porta")),"LAB n\227o respondeu","timeout")
srv.files["/nexusnet.db.tmp"]=srv.files["/nexusnet.db"] srv.files["/nexusnet.db"]=nil
start(srv,SRC,nil,"server") eq(cli(a,"get","porta"),"aberta agora","recovers tmp")
local r={} a.after=function(lib) local c=lib.connect() r.set=c:set("t",{x=1,ok=false}) r.t=c:get("t") c:set("f",false) r.f=c:get("f") r.dev=c:devices() r.from,r.data=c:receive(5) end
start(a,SRC,nil,"/nexusnet","/nexusnet.lua") run(1) eq(a.err,nil,"lib")
eq(r.set,true,"lib set") eq(r.t.x,1,"table") eq(r.t.ok,false,"table false") eq(r.f,false,"false") eq(type(r.dev),"table","devices")
a.after=nil eq(cli(b,"send","a","oi lib"),"Enviado para 1","send lib") eq(r.data,"oi lib","lib receive")
eq(cli(a,"del","porta"),"OK","del") eq(cli(a,"get","porta"),"(n\227o existe)","del get")
assert(cli(a,"set","k"):find("nexusnet server")) assert(cli(a):find("nexusnet server"))
a.modem=false assert(select(2,cli(a,"keys")):find("Nenhum modem"))

-- ===== shared folder =====
pcs={} hosts={}
local W="/shared/"
local function wr(p,f,t) if t then p.put(W..f,t) else p.files[W..f]=nil end end
local function tree(p) local o={} for k,v in pairs(p.files) do if k:sub(1,8)==W then o[#o+1]=k.."="..v end end table.sort(o) return table.concat(o,"\n") end
local s,a,b,c=pc(1,cfg"srv"),pc(2,cfg"a"),pc(3,cfg"b"),pc(4,cfg"c")
start(s,SRC,nil,"server") for _,p in ipairs{a,b,c} do start(p,SRC,nil,"share") end run(5)
for _,p in ipairs{s,a,b,c} do eq(p.err,nil,"share") end
wr(a,"nota.txt","oi do a") wr(a,"sub/x/bin",string.char(0,255,13,10).."z") run(6)
eq(b.files[W.."nota.txt"],"oi do a","a->b") eq(c.files[W.."sub/x/bin"],string.char(0,255,13,10).."z","binary in subfolder")
wr(b,"nota.txt","editado no b") run(6) eq(a.files[W.."nota.txt"],"editado no b","edit b->a")
wr(s,"srv.txt","") run(6) eq(a.files[W.."srv.txt"],"","server->a, empty")
wr(c,"srv.txt",nil) run(6) eq(a.files[W.."srv.txt"],nil,"delete") eq(s.files[W.."srv.txt"],nil,"delete srv")
wr(a,"nota.txt","AAA") wr(b,"nota.txt","BBB") run(12)
eq(tree(a),tree(b),"conflict converges") eq(tree(a),tree(s),"conflict srv") assert(tree(a):find("AAA") and tree(a):find("BBB") and tree(a):find("conflito")) n=n+1
wr(a,"nota.txt",nil) wr(b,"nota.txt","editei") run(12) eq(a.files[W.."nota.txt"],"editei","edit beats delete")
-- Ctrl+T does not stop the sync
a.q[#a.q+1]={"TERM"} run(1) wr(b,"t","1") run(8) eq(a.files[W.."t"],"1","ctrl+t")
-- offline and back
s.co=nil wr(a,"off","1") run(30) assert(a.co) start(s,SRC,nil,"server") run(20) eq(c.files[W.."off"],"1","server came back")
-- server swapped: nobody loses anything
local before=tree(a) s.files=cfg"srv" s.dirs={} s.co=nil start(s,SRC,nil,"server") run(20) eq(tree(s),before,"new server recovers") eq(tree(a),before,"client intact")
-- folder deleted on one client: it comes back and is not deleted on the others
for k in pairs(a.files) do if k:sub(1,8)==W then a.files[k]=nil end end for k in pairs(a.dirs) do a.dirs[k]=nil end run(12) eq(tree(a),before,"local folder comes back") eq(tree(b),before,"others intact")
-- malicious requests
for _,bad in ipairs{"../nexusnet.cfg","/x","a/../../y",""} do s.q[#s.q+1]={9,{kind="req",op="write",seq=1,name="m",pass="x",path=bad,data="z"}} end
pc(9) run(2) for k in pairs(s.files) do assert(k:sub(1,8)==W or k:match("^/nexusnet%.[a-z]+$"),k) end assert(s.files["/nexusnet.cfg"]:find("casa")) n=n+1 pcs[9]=nil
-- random: always converges and no edit is lost without a copy
math.randomseed(42) local all={s,a,b,c}
for round=1,60 do
  for _=1,math.random(1,5) do local p=all[math.random(4)] local f=({"f1","f2","d/f3","d/e/f4"})[math.random(4)]
    if math.random(4)==1 then wr(p,f,nil) else wr(p,f,"v"..math.random(1e6)) end if math.random(2)==1 then run(math.random()*3) end end
  run(16) for i=2,4 do eq(tree(all[i]),tree(s),"random "..round) assert(all[i].co,all[i].err) end end
-- wrong password gets no access
local m=pc(5,cfg("mau","errada")) eq(select(2,cli(m,"sync")),"senha errada","sync password")

-- ===== disk full: the game raises an error on write =====
pcs={} hosts={}
local s,a,b=pc(1,cfg"srv"),pc(2,cfg"a"),pc(3,cfg"b")
s.prog="server/nexusnet.lua" start(s,SRC,nil,"server") start(a,SRC,nil,"share") start(b,SRC,nil,"share") run(5)
a.full=true a.files["/nexusnet.log"]=string.rep("x",100) wr(b,"cheio","1") run(12)
assert(a.co,"failed: disk full killed the client: "..tostring(a.err))
for k in pairs(a.files) do assert(not k:find("%.tmp$") and not k:find("%.part$"),"failed: left over "..k) end
a.full=false run(12) eq(a.files[W.."cheio"],"1","failed: with space it syncs again")
s.full=true wr(b,"mais","2") run(12) assert(s.co,"failed: disk full killed the LAB: "..tostring(s.err))
local c=pc(4,cfg"c") assert(select(2,cli(c,"set","k","v")):find("sem espa\231o"),"failed: set with no reason")
s.full=false run(12) eq(s.files[W.."mais"],"2","LAB receives again")
local d=pc(5) d.full=true d.prog="server/nexusnet.lua" start(d,SRC,nil,"install","pc") run(5)
assert(tostring(d.err):find("sem espa\231o"),"failed: install with no reason: "..tostring(d.err)) eq(d.rebooted,nil,"no reboot")
local i=pc(6) i.full=true WEB=SRC i.noblock=true i.prog="wget.lua" start(i,INSTALL,nil,"pc") assert(tostring(i.err):find("sem espa\231o"),"failed: installer: "..tostring(i.err)) WEB=nil
for k in pairs(i.files) do assert(k=="/wget.lua","failed: left "..k) end
-- the LAB running in the background (boot) logs, and a full log does not bring it down
pcs={} hosts={} local s,a=pc(1,{["/nexusnet.cfg"]=ser{network="casa",name="srv",pass="x",role="server"}}),pc(2,cfg"a")
s.prog="server/nexusnet.lua" start(s,SRC,nil,"boot") run(3) s.full=true
assert(select(2,cli(a,"set","k","v")):find("sem espa\231o")) assert(s.co,"failed: "..tostring(s.err))
eq(cli(a,"keys"),"","LAB keeps serving")

-- ===== update =====
pcs={} hosts={} WEB=nil
local function ver(v,extra) return (SRC:gsub("\nlocal VERSION = %d+","\nlocal VERSION = "..v..(extra or ""),1)) end
local PG="/server/nexusnet.lua"
local function boot(p) p.prog="server/nexusnet.lua" start(p,p.files[PG] or SRC,nil,"boot") end
local function rcfg(name,role) return {["/nexusnet.cfg"]=ser{network="casa",name=name,pass="x",role=role}} end
local s,a,b=pc(1,rcfg("srv","server")),pc(2,rcfg("a","client")),pc(3,rcfg("b","client"))
boot(s) boot(a) boot(b) run(10) wr(a,"z","1") run(8) eq(b.files[W.."z"],"1","boot syncs")
WEB=ver(50) run(700) for _,p in ipairs{s,a,b} do eq(p.files[PG],WEB,"all on 50") eq(p.err,nil,"alive") assert(p.co) end
wr(b,"z","2") run(8) eq(a.files[W.."z"],"2","sync after update")
eq(a.shell,"shell","shell intact") eq(#a.runs,1,"shell did not restart")
local good=WEB
for _,bad in ipairs{ver(60):sub(1,9000),"<html>404</html>",ver(61).."\n)(",ver(62):gsub("local function serve%(cfg, opts%)","local function serve(cfg, opts) error('bug')"),ver(40)} do WEB=bad run(700)
  for _,p in ipairs{s,a,b} do eq(p.files[PG],good,"bad version rejected") end wr(a,"z","r"..#bad) run(12) eq(b.files[W.."z"],"r"..#bad,"works after bad version") end
s.q[#s.q+1]={"TERM"} a.q[#a.q+1]={"TERM"} run(5) wr(a,"z","T") run(12) eq(b.files[W.."z"],"T","ctrl+t at boot")
WEB=ver(70) run(700) eq(b.files[PG],WEB,"updates after failures")
-- modem attached after power on
b.modem=false boot(b) run(20) b.modem=true run(20) wr(a,"z","M") run(10) eq(b.files[W.."z"],"M","modem later")
-- ===== install =====
pcs={} hosts={} WEB=nil
local s=pc(1,{["/startup.lua"]='print("oi")\nshell.run("/server/nexusnet share system/mirror")\nshell.run("/server/nexusnet server")'})
s.prog="server/nexusnet.lua" start(s,SRC,nil,"install","lab") run(5) eq(s.err,nil,"install") eq(s.rebooted,true,"reboot")
eq(s.files[W.."funcionou.txt"],"funcionou","test file")
eq(s.files["/startup-antigo.lua"],'print("oi")\nshell.run("system/mirror")\n-- shell.run("/server/nexusnet server")',"startup kept")
assert(s.files["/startup.bak"]:find("share system/mirror")) assert(s.files["/startup.lua"]:find("NEXUSNET%-AUTO"))
start(s,SRC,nil,"install") run(5) eq(s.err,nil,"reinstall") assert(s.files["/startup-antigo.lua"]:find("system/mirror"))
s.drive=true s.files["/disk/startup.lua"]="meu" assert(select(2,cli(s,"disk")):find("Use outro")) eq(s.files["/disk/startup.lua"],"meu","user's floppy")
s.files["/disk/startup.lua"]=nil cli(s,"disk") eq(s.err,nil,"disk")
local a=pc(2) a.drive=true for k,v in pairs(s.files) do if k:sub(1,6)=="/disk/" then a.files[k]=v end end
a.prog="disk/startup.lua" a.noblock=true start(a,a.files["/disk/startup.lua"],nil) eq(a.err,nil,"disk startup") eq(a.runs[1],"/disk/nexusnet.lua fromdisk /disk","disk run") eq(a.runs[2],"/startup.lua","disk boot")
a.prog="disk/nexusnet.lua" a.noblock=nil start(a,SRC,nil,"fromdisk","/disk") eq(a.err,nil,"fromdisk")
s.runs=nil boot(s) boot(a) run(12) eq(a.files[W.."funcionou.txt"],"funcionou","floppy PC gets the file") eq(s.shell,"/startup-antigo.lua","old startup runs")
start(s,SRC,nil,"fromdisk","/disk") assert(s.files["/nexusnet.cfg"]:find('"server"'),"floppy does not demote the main")
assert(a.files["/nexusnet.status"]:find("Conectado ao LAB %(ID 1%)")) assert(s.files["/nexusnet.status"]:find("PCs: pc2"))
-- no prompts: another PC just picks "pc" and finds the LAB
local s=pc(1,s.files) s.drive=nil s.files["/startup-antigo.lua"]=nil boot(s)
-- boot does not return, so it runs the /startup folder itself, in order, before the shell
do local m=pc(9,{["/startup/zz.lua"]="x",["/startup/aa.lua"]="x"}) m.prog="server/nexusnet.lua" start(m,SRC,nil,"install","pc") run(5) eq(m.err,nil,"install with startup folder") m.runs=nil m.noblock=true m.once=true m.dirs["/startup"]=true boot(m) run(3)
eq(m.runs and m.runs[1],"/startup/aa.lua","startup folder") eq(m.runs[2],"/startup/zz.lua","startup folder in order") eq(m.runs[3],"shell","shell after folder") m.co=nil end
local d=pc(6) d.prog="server/nexusnet.lua" start(d,SRC,nil,"install","pc") run(5) eq(d.err,nil,"install pc") eq(d.rebooted,true,"pc reboots") boot(d) run(8)
eq(d.files[W.."funcionou.txt"],"funcionou","PC finds the LAB by itself") assert(d.dirs["/shared"])
-- there is only one LAB; the refusal changes nothing
local cfgd=d.files["/nexusnet.cfg"] assert(select(2,cli(d,"install","lab")):find("j\225 \233 o LAB")) eq(d.files["/nexusnet.cfg"],cfgd,"refusal changes nothing")
-- LAB swap: the others follow without being touched
s.co=nil hosts={} start(s,SRC,nil,"install","pc") run(5) eq(s.err,nil,"LAB becomes pc") start(d,SRC,nil,"install","lab") run(5) eq(d.err,nil,"pc becomes LAB")
boot(d) boot(s) run(20) wr(d,"novo","1") run(20) eq(s.files[W.."novo"],"1","old LAB follows the new") eq(a.files[W.."novo"],"1","third PC follows the new LAB by itself")
assert(a.files["/nexusnet.status"]:find("ID 6"))
-- a fake LAB does not send programs: the code comes from the internet
WEB=nil local before=a.files[PG] d.co=nil hosts={lab=6} d.files[PG]=ver(90) boot(d) run(300) eq(a.files[PG],before,"does not accept a program from the LAB") wr(d,"n2","1") run(10) eq(a.files[W.."n2"],"1","but keeps syncing")
WEB=ver(90) run(100) eq(a.files[PG],WEB,"updates from the internet")
local nomodem=pc(7) nomodem.modem=false assert(select(2,cli(nomodem,"install","pc")):find("modem")) eq(nomodem.files["/startup.lua"],nil,"no modem, no install")
assert(select(2,cli(pc(8),"install","xyz")):find("install lab"))
-- install.lua
WEB=SRC local c=pc(4) c.noblock=true c.prog="wget.lua" start(c,INSTALL,nil,"lab") eq(c.err,nil,"install.lua") eq(c.files[PG],SRC,"downloaded") eq(c.shell,PG.." install lab","calls install")
print("NEXUSNET OK",n.." checks")
