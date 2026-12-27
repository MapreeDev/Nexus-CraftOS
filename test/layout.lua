colors={} 
local d=os.getenv("ENG") or "src/nexus/engine"
local E=assert(loadfile(d.."/init.lua"))(d)
local fails=0
local function eq(a,b,m) if a~=b then fails=fails+1 print("FALHOU "..m..": "..tostring(a).." ~= "..tostring(b)) end end
local function page(html,cols)
  local p=E.parse{html=html,entities=function(s) return s end,load=function() return {} end}
  local pg=E.render(p,{cols=cols or 40,rows=20}) local s=E.strip(pg,1,pg.h,function() end) return pg,s
end
local function blocks(t) local n=0 for i=1,#(t or "") do local b=t:byte(i) if b>=128 and b<160 then n=n+1 end end return n end
local H="<style>body{margin:0}h1{margin:0;font-size:32px}p{margin:0}</style>"
-- titulo grande: duas linhas de blocos, o paragrafo vem depois
local pg,s=page(H.."<h1>Ol\225 mundo</h1><p>texto</p>")
eq(pg.h,3,"h1 ocupa 2 linhas") eq(blocks(s.text[1])>3 and blocks(s.text[2])>3,true,"desenhado com blocos") eq(s.text[3]:sub(1,5),"texto","p normal")
-- palavra que nao cabe: texto normal
pg,s=page(H.."<h1>Extraordinariamente</h1>",20)
eq(s.text[1]:sub(1,19),"Extraordinariamente","sem espaco fica normal")
-- quebra de linha com a largura grande
pg=page(H.."<h1>abc def ghi</h1>",16) eq(pg.h,4,"quebra em duas")
-- fonte pequena continua normal
pg,s=page("<style>body{margin:0}</style><p style='margin:0'>abc</p>") eq(s.text[1]:sub(1,3),"abc","normal")
-- proporcao: celula 8x12, um bloco de 48px tem 4 linhas
pg=page("<style>body{margin:0}</style><div style='height:48px;background:red'></div>") eq(pg.h,4,"celula 8x12")
print(fails==0 and "LAYOUT OK" or fails.." falhas")
-- clearfix por ::after: o pai contem o float
pg,s=page([[<style>body{margin:0}.f{float:left;width:100%;height:48px}.cw:after{content:"";display:block;clear:both}.r{border:1px solid red}</style><div class=cw><div class=f>a</div></div><div class=r>res</div>]])
local y for i=1,pg.h do if blocks(s.text[i])>0 then y=i break end end eq(y and y>=5,true,"clearfix contem o float (borda na linha "..tostring(y)..")")
print(fails==0 and "CLEARFIX OK" or fails.." falhas")
pg,s=page([[<style>body{margin:0}td{padding:0}</style><table><tr><td valign=top>1.<td>a<br>b<br>c</tr></table>]])
eq((s.text[1] or ""):sub(1,2),"1.","valign=top")
print(fails==0 and "VALIGN OK" or fails.." falhas")
