_ENV=_ENV or _G dofile("test/sim.lua")
local n=0
local steps={
 function() shot(MON,"s1m") shot(PC,"s1p") Q[1]={"monitor_touch","right",5,24} end,
 function() shot(MON,"s2m") Q[1]={"mouse_scroll",1,5,5} end,
 function() for c in ("example.com"):gmatch(".") do Q[#Q+1]={"char",c} end Q[#Q+1]={"key","enter"} end,
 function() shot(PC,"s3p") print("ex:",PC.rows[1][1]) Q[1]={"mouse_click",1,2,1} end,
 function() print("voltar:",PC.rows[1][1]) MON=nil MONS.right=nil local t=(function() local k=PC return k end)() Q[1]={"peripheral_detach","right"} end,
 function() shot(PC,"s4p") Q[1]={"char","x"} Q[2]={"key","backspace"} for c in ("site-que-nao-existe-123.com"):gmatch(".") do Q[#Q+1]={"char",c} end Q[#Q+1]={"key","enter"} end,
 function() shot(PC,"s5p") Q[1]={"mouse_click",1,2,1} end,
 function() for c in ("home"):gmatch(".") do Q[#Q+1]={"char",c} end Q[#Q+1]={"key","enter"} end,
 function() shot(PC,"s6p") end}
function IDLE() n=n+1 if not steps[n] then return nil end steps[n]() return table.remove(Q,1) or {"nada"} end
assert(loadfile("/nexus/web.lua"))("neotrip.ai")
print("APP OK")
