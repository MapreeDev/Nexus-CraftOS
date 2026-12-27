package.preload["cc.audio.dfpwm"]=function() return {make_decoder=function() return function() return {} end end} end
-- full page, using the real browser: scrolls screen by screen and takes screenshots
dofile("test/sim.lua") local site,W0,H0,maxp=arg[1],tonumber(arg[2]),tonumber(arg[3]),tonumber(arg[4] or 99)
MON=nil local m local n,k=0,0
MONS.right.w,MONS.right.h=W0,H0 local m=MONS.right
local fl
function IDLE() if not fl then fl=true return {"web_img"} end fl=false k=k+1 shot(m,(os.getenv("OUT") or "full_")..k) if k>=maxp or m.rows[H0][1]:find("100%%") then return nil end
 return {"key","pageDown"} end
local ok,e=pcall(assert(loadfile("/nexus/web.lua")),site) print(ok,e,"telas",k, ("%.1fs"):format(os.clock())) if os.getenv("NOTES") then print(NOTES) end
