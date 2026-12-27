dofile("test/env.lua")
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
-- display:table sem linhas (figure com legenda) nao esmaga o conteudo numa coluna de 1 letra
local function first(src) local _, q = page("<style>body{margin:0}</style>" .. src) return q.text[1] or "" end
eq(first("<div style='display:table'><div style='display:table-caption'>legenda</div></div>"):sub(1,7),"legenda","legenda de tabela")
-- ::before/::after com content, font-size:0 e align=center
eq(first("<style>p{margin:0}p::before{content:'a '}p::after{content:' c'}</style><p>b</p>"):sub(1,5),"a b c","pseudo com texto")
eq(first("<div style='font-size:0'>some</div><div>fica</div>"):sub(1,4),"fica","font-size 0 nao aparece")
eq(first("<div align=center>meio</div>"):find("meio")>15,true,"align=center")
-- linhas e celulas soltas num bloco viram tabela
eq(first("<table style='display:block'><tr><td style='padding:0'>aa</td><td>bb</td></tr></table>"):find("aa.-bb")~=nil,true,"tabela anonima")
-- clearfix por ::after: o pai contem o float
pg,s=page([[<style>body{margin:0}.f{float:left;width:100%;height:48px}.cw:after{content:"";display:block;clear:both}.r{border:1px solid red}</style><div class=cw><div class=f>a</div></div><div class=r>res</div>]])
local y for i=1,pg.h do if blocks(s.text[i])>0 then y=i break end end eq(y and y>=5,true,"clearfix contem o float (borda na linha "..tostring(y)..")")
print(fails==0 and "CLEARFIX OK" or fails.." falhas")
pg,s=page([[<style>body{margin:0}td{padding:0}</style><table><tr><td valign=top>1.<td>a<br>b<br>c</tr></table>]])
eq((s.text[1] or ""):sub(1,2),"1.","valign=top")
print(fails==0 and "VALIGN OK" or fails.." falhas")
-- fonte dos titulos: minusculas, acentos, 3 linhas nos titulos muito grandes
local function art(t) local _,s=page(H..t) return table.concat(s.text,"\n") end
eq(art("<h1>abc</h1>")~=art("<h1>ABC</h1>"),true,"minusculas tem desenho proprio")
eq(art("<h1>e</h1>")~=art("<h1>\233</h1>"),true,"acento aparece")
pg,s=page(H.."<h1 style='font-size:48px'>Ola</h1><p>texto</p>")
eq(pg.h,4,"48px ocupa 3 linhas") eq(blocks(s.text[3])>0,true,"terceira linha desenhada")
pg=page(H.."<h1 style='font-size:48px'>Extraordinario</h1>",36) eq(pg.h,2,"sem largura para 3 linhas usa a de 2")
print(fails==0 and "FONTE OK" or fails.." falhas")
-- linhas de tabela caem na grade (lista do Hacker News)
pg,s=page("<style>body{margin:0}td{padding:0}</style><table><tr><td><div style='height:17px'>a</div></td></tr><tr><td>b</td></tr><tr style='height:5px'></tr><tr><td>c</td></tr></table>")
eq(pg.h,4,"tabela na grade") eq(s.text[2]:sub(1,1),"b","sem linha vazia no meio do item") eq(s.text[4]:sub(1,1),"c","espacador vira 1 linha")
-- atributos antigos: bgcolor e width
pg,s=page("<style>body{margin:0}td{padding:0}</style><table width='50%' bgcolor='#ff0000'><tr><td>x</td></tr></table>",20)
eq(s.bg[1]:sub(10,10)==s.bg[1]:sub(1,1) and s.bg[1]:sub(11,11)~=s.bg[1]:sub(1,1),true,"bgcolor e width")
-- img so com srcset
local seen
local p=E.parse{html="<img srcset='a.jpg 540w, b.jpg 810w' width=80 height=48>",entities=function(x) return x end,load=function() return {} end}
E.strip(E.render(p,{cols=20,rows=20}),1,4,function(b) seen=b.src end) eq(seen,"a.jpg","srcset")
-- mascara sem suporte: nada de quadrado preto; o rotulo aparece
pg,s=page("<style>body{margin:0}span{display:block;width:80px;height:12px;background:#000;-webkit-mask:url(a.png)}</style><span aria-label=Meta></span>",20)
eq(s.text[1]:sub(1,4),"Meta","rotulo da mascara") eq(s.pal[tonumber(s.bg[1]:sub(8,8),16)+1]==0,false,"sem bloco preto")
-- botao: o texto fica no meio da caixa
for _,h in ipairs{48,60} do
  pg,s=page("<style>body{margin:0}a{display:flex;align-items:center;justify-content:center;background:#f00;height:"..h.."px;width:160px}</style><a>ok</a><p style='margin:0'>fim</p>",20)
  local first,last,text for y=1,pg.h do local red=s.pal[tonumber(s.bg[y]:sub(2,2),16)+1]==0xff0000 if red then first=first or y last=y end if s.text[y]:find("ok") then text=y end end
  eq(text-first,last-text,"botao de "..h.."px centrado ("..tostring(first).." "..tostring(text).." "..tostring(last)..")")
end
-- cantos arredondados usam os sub-pontos
pg,s=page("<style>body{margin:0}div{background:#f00;border-radius:12px;height:36px;width:80px}</style><div></div>",20)
eq(blocks(s.text[1]:sub(1,1)),1,"canto arredondado") eq(blocks(s.text[1]:sub(5,5)),0,"meio liso") eq(blocks(s.text[2]:sub(1,1)),0,"lado liso")
-- campo de uma linha: caixa visivel, com o texto de exemplo
pg,s=page("<style>body{margin:0}</style><input placeholder=Busca>",30)
eq(s.text[1]:sub(1,5),"Busca","placeholder") eq(s.bg[1]:sub(1,1)~=s.bg[1]:sub(30,30),true,"campo tem fundo")
-- logo ilegivel vira o texto alternativo
p=E.parse{html="<style>body{margin:0}</style><img alt='Logo' src=l.svg width=80 height=24>",entities=function(x) return x end,load=function() return {} end}
pg=E.render(p,{cols=20,rows=20})
local a,px={},{} for i=1,20*6 do a[i]=0.4 px[i]=0 end
s=E.strip(pg,1,2,function(_,_,_,tw,th) return {w=tw,h=th,px=px,a=a,exact=true} end)
eq((s.text[1]..s.text[2]):find("Logo")~=nil,true,"alt no lugar do borrao")
-- caixa de proporcao: height:0 com padding percentual ainda tem altura
pg=page("<style>*{box-sizing:border-box}body{margin:0}div{height:0;padding-top:50%;background:#000}</style><div></div>",20)
eq(pg.h,7,"padding maior que height")
-- icone alto em linha de tabela nao cria linha vazia
pg,s=page("<style>body{margin:0}td{padding:0}</style><table><tr><td><div style='width:8px;height:10px;margin:3px 0 6px'></div></td><td>titulo</td></tr><tr><td></td><td>sub</td></tr></table>")
eq(s.text[2]:find("sub")~=nil,true,"sem linha vazia")
-- botao de uma linha com borda nao risca o texto
pg,s=page("<style>body{margin:0}button{height:14px;border:1px solid #888;background:#eee}</style><button>Ir</button>",20)
eq(blocks(s.text[1]),0,"sem riscos")
-- imagem com height:100% dentro de caixa com altura
p=E.parse{html="<style>body{margin:0}div{height:96px}img{width:100%;height:100%}</style><div><img src=a.jpg></div>",entities=function(x) return x end,load=function() return {} end}
local ih E.strip(E.render(p,{cols=20,rows=20}),1,8,function(_,_,h) ih=h end) eq(ih,96,"altura da imagem em linha")
-- selo e valor absolutos na mesma linha nao se encavalam (letra nossa e mais larga)
pg,s=page("<style>body{margin:0}div{position:relative;height:24px;width:160px}span{position:absolute;top:0;font-size:8px;white-space:nowrap}.a{left:96px}.b{right:0}</style><div><span class=a>Aberto</span><span class=b>R$ 800,00</span></div>",20)
eq(s.text[1]:find("Aberto R$ 800,00",1,true)~=nil,true,"selo antes do valor: "..s.text[1])
-- gradiente com parada em calc() e "0": corte seco, sem degrade (abas do MediaWiki)
pg,s=page("<style>body{margin:0}div{height:24px;width:160px;background:linear-gradient(to right,#f00 calc(100% - 40px),transparent 0)}</style><div></div>",20)
local function red(x) return s.pal[tonumber(s.bg[1]:sub(x,x),16)+1]==0xff0000 end
eq(red(1) and red(8) and red(15),true,"cor cheia ate o corte") eq(red(16) or red(20),false,"depois do corte nada")
print(fails==0 and "APARENCIA OK" or fails.." falhas")
-- link/botao so com icone de mascara (que nao desenhamos) mostra o nome escondido
local I="<style>body{margin:0}.i{display:inline-block;width:20px;height:20px;background:#000;mask-image:url(x.svg)}.h{position:absolute;clip:rect(1px,1px,1px,1px)}</style>"
eq(first(I.."<a href=/s title=Pesquisar><span class=i></span>\n <span class=h>Busca</span></a>"):sub(1,5),"Busca","icone: texto escondido")
eq(first(I.."<a href=/s title=Pesquisar><span class=i></span></a>"):sub(1,9),"Pesquisar","icone: titulo")
eq(first(I.."<a href=/s title=Pesquisar><span class=i></span>ir</a>"):find("Pesquisar"),nil,"com texto visivel fica como esta")
eq(first(I.."<a href=/s title=Pesquisar><span class=i></span><span style=display:none>oculto</span><script>x()</script></a>"):sub(1,9),"Pesquisar","icone: sem display:none")
print(fails==0 and "ICONE OK" or fails.." falhas")
-- titulo: a altura de linha do CSS vale, como no navegador (o enfeite abaixo dele nao sobe)
do
  local H2 = "<style>body{margin:0;line-height:1.5}h1{margin:0;font-size:32px}p{margin:0}</style>"
  local pg, s = page(H2 .. "<h1>Ola</h1><p>texto</p>")
  eq(pg.h, 5, "h1 com line-height 1.5 herdado ocupa 48px") eq(s.text[5]:sub(1, 5), "texto", "p depois")
  eq(blocks(s.text[2]) > 3 and blocks(s.text[3]) > 3, true, "letras no meio da linha")
  pg = page(H2 .. "<h1 style='line-height:4.5rem'>Ola</h1>") eq(pg.h, 6, "em rem")
  pg = page(H2 .. "<h1 style='font:32px/200% serif'>Ola</h1>") eq(pg.h, 6, "atalho font")
  pg = page(H2 .. "<h1 style='line-height:1'>Ola</h1>") eq(pg.h, 3, "nunca menor que o desenho (32px)")
  pg, s = page(H2 .. "<p>um</p><p>dois</p>") eq(s.text[2]:sub(1, 4), "dois", "texto comum continua uma letra por linha")
  print(fails == 0 and "ALTURA OK" or fails .. " falhas")
end
-- campo de uma linha sem borda nem fundo (busca do duckduckgo em tela estreita): pintava a pagina inteira de preto
do
  local ok, _, s = pcall(page, "<style>body{margin:0}input{border:0;background:transparent;padding:0;height:12px}</style><input value=busca><div>depois</div>")
  eq(ok, true, "campo sem borda pinta")
  eq(ok and s.text[2]:sub(1, 6), "depois", "o resto aparece")
  print(fails == 0 and "CAMPO SEM BORDA OK" or fails .. " falhas")
end
-- grade: min-content/max-content nao esticam com a sobra (lista lateral de issues do GitHub)
do local function first(src) local _, q = page("<style>body{margin:0}</style>" .. src, 40) return q.text[1] end
eq(first([[<div style='display:grid;grid-template-columns:min-content min-content minmax(0,auto);width:320px'><span style='grid-column:2'>*</span><span style='grid-column:3'>abc</span></div>]]):sub(1,4),"*abc","min-content nao estica")
eq(first([[<div style='display:grid;grid-template-columns:max-content auto;width:320px'><span>ab</span><span>cd</span></div>]]):sub(1,4),"abcd","max-content nao estica")
eq(first([[<div style='display:grid;grid-template-columns:min-content auto;width:320px'><span>ab cd</span><span>e</span></div>]]):sub(1,3),"abe","min-content fica na menor palavra") end
print(fails==0 and "GRADE OK" or fails.." falhas")
-- item de grade com min-width:0 nao alarga a coluna automatica (react.dev em tela estreita)
do local _, q = page([[<style>body{margin:0}pre{margin:0}</style><div style='display:grid;grid-template-columns:auto'><main style='min-width:0'><p style='margin:0'>um dois tres quatro</p><pre style='overflow:auto'>xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx</pre></main></div>]], 12)
eq(q.text[2]:sub(1,6),"quatro","min-width:0 deixa quebrar") end
print(fails==0 and "MINW OK" or fails.." falhas")
-- minmax(0,..) nao pede a largura do conteudo nem passa da tela (grid-cols-N do Tailwind)
do local _, q = page([[<style>body{margin:0}</style><div style='display:grid'><section><div style='display:grid;grid-template-columns:repeat(1,minmax(0,1fr))'><div style='white-space:nowrap;overflow:hidden'>xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx</div></div><p style='margin:0'>um dois tres quatro</p></section></div>]], 12)
eq(q.text[3]:sub(1,6),"quatro","1fr com minimo 0 nao alarga o pai")
_, q = page([[<style>body{margin:0}p{margin:0}</style><div style='display:grid;grid-template-columns:minmax(0,600px)'><p>um dois tres quatro</p></div>]], 12)
eq(q.text[2]:sub(1,6),"quatro","minmax(0,600px) encolhe ate a tela") end
print(fails==0 and "MINMAX OK" or fails.." falhas")
-- contador (pilula de 18px) fica na linha do texto da aba, sem subir
do local _, q = page([[<style>body{margin:0}</style><div style='height:128px'></div><div style='display:flex;align-items:center;height:32px'><span>Issues </span><span style='display:inline-block;font-size:12px;line-height:12px;padding:2px 6px;border:1px solid red;border-radius:9px;background:#ddd'>118</span></div>]], 30)
local a, b for y, t in ipairs(q.text) do if t:find("Issues") then a = y end if t:find("118") then b = y end end
eq(b, a, "contador na linha da aba") eq(q.bg[a]:find("[^"..q.bg[a]:sub(30,30).."]") ~= nil, true, "fundo da pilula na linha do texto") end
print(fails==0 and "PILULA OK" or fails.." falhas")
-- SVG como foto diz o seu tamanho (selos do README sem width/height)
do local im = E.decode('<svg xmlns="http://www.w3.org/2000/svg" width="126.5" height="28"><rect width="126.5" height="28" fill="#333"/></svg>', 96, 64, 24, 16, {0,0,0,1})
eq(im.nw, 127, "largura do SVG") eq(im.nh, 28, "altura do SVG")
im = E.decode('<svg width="100%" height="28" viewBox="0 0 10 10"><rect width="10" height="10"/></svg>', 96, 64, 24, 16, {0,0,0,1})
eq(im.nw, nil, "sem tamanho em px nao inventa") end
print(fails==0 and "SVGSIZE OK" or fails.." falhas")
-- linha com caixa de 28px vira linhas inteiras: fileiras de selos ficam iguais
do local _, q = page([[<style>body{margin:0}p{margin:0}</style><p><img width=64 height=28> <img width=64 height=28> <img width=64 height=28> <img width=64 height=28></p><p>fim</p>]], 17)
eq(q.text[5]:sub(1,3),"fim","duas fileiras de 28px sao 4 linhas") end
print(fails==0 and "FILEIRA OK" or fails.." falhas")
-- botao de uma linha nao vira ponta: cantos redondos so com 2 linhas ou mais
do local _, q = page([[<style>body{margin:0}div{background:#f00;border-radius:6px;height:12px;width:80px}</style><div></div>]], 20)
eq(blocks(q.text[1]),0,"uma linha fica reta") end
print(fails==0 and "PONTA OK" or fails.." falhas")
-- botao com borda transparente nao ganha fundo cinza
do local _, q = page([[<style>body{margin:0;background:#fff}a{display:inline-block;border:1px solid #fff0;padding:0 8px}</style><a href=x>Tags</a>]], 20)
eq(q.bg[1]:sub(1,1), q.bg[1]:sub(20,20), "fundo igual ao da pagina") end
print(fails==0 and "TRANSPARENTE OK" or fails.." falhas")
-- h2 de 24px (README, artigos) sai maior que o texto
do local _, q = page("<style>body{margin:0}h2{margin:0;font-size:24px}</style><h2>Tech</h2>", 20)
eq(blocks(q.text[1]) > 0, true, "h2 em blocos") end
print(fails==0 and "H2 OK" or fails.." falhas")
-- avatar redondo com borda nao ganha moldura quadrada
do local _, q = page([[<style>body{margin:0}img{display:block;border-radius:50%;border:1px solid red}</style><img width=80 height=72>]], 20)
local n = 0 for y = 2, 5 do n = n + blocks(q.text[y]:sub(1,1)) end eq(n, 0, "sem risco na lateral") end
print(fails==0 and "AVATAR OK" or fails.." falhas")
-- campo com moldura de 2 linhas e texto numa delas vira 1 linha (a borda nao passa pelo texto)
do local _, q = page([[<style>body{margin:0}.g{height:21px}.w{display:flex;box-sizing:border-box;height:32px;border:1px solid red;align-items:center;width:160px}</style><div class=g></div><div class=w><span>Go to file</span></div>]], 30)
local y for i, t in ipairs(q.text) do if t:find("Go to") then y = i end end
eq(blocks(q.text[y - 1] or "") + blocks(q.text[y + 1] or ""), 0, "sem pedaco de borda fora da linha do texto") eq(blocks(q.text[y]) <= 2, true, "sem risco entre as letras") end
print(fails==0 and "MOLDURA OK" or fails.." falhas")
-- aba ativa: o ::after absoluto de 2px e o sublinhado, nao uma pelicula
do local _, q = page([[<style>body{margin:0}a{position:relative;display:inline-block;height:24px;width:80px}a::after{content:"";position:absolute;left:0;right:0;bottom:-6px;height:2px;background:#fd8c73}</style><a>Code</a>]], 20)
eq(blocks(q.text[3] or "") >= 8, true, "risco sob a aba") end
print(fails==0 and "ABA OK" or fails.." falhas")
-- risco na borda de baixo de uma caixa que corta (barra de abas com overflow hidden) continua visivel
do local _, q = page([[<style>body{margin:0}nav{height:48px;overflow:hidden}div{height:46px}hr{margin:0;border:0;height:2px;background:#fd8c73}</style><nav><div></div><hr></nav>]], 20)
eq(blocks(q.text[4] or ""), 20, "risco na ultima linha da caixa") end
print(fails==0 and "CORTE OK" or fails.." falhas")
-- a background image never asks the browser to rebuild the page: its stand-in node already has a ratio
do local got
local p = E.parse{html = "<style>div{width:80px;height:24px;background:url(a.svg) no-repeat}</style><div></div>", entities = function(s) return s end, load = function() return {} end}
E.strip(E.render(p, {cols = 20, rows = 10}), 1, 4, function(b) got = b end)
eq(got and got.n.attrs.nxratio ~= nil, true, "background stand-in has a ratio") end
print(fails==0 and "BGRATIO OK" or fails.." falhas")
-- 24px text that is not a heading stays plain
do local _, q = page("<style>body{margin:0}div{font-size:24px}</style><div>Milk</div>", 20)
eq(q.text[1]:sub(1,4), "Milk", "24px body text stays plain") end
print(fails==0 and "PLAIN24 OK" or fails.." falhas")
-- <center> also centers a narrow table (Hacker News)
do local _, q = page("<style>body{margin:0}td{padding:0}</style><center><table style='width:80px'><tr><td style='text-align:left'>item</td></tr></table></center>", 20)
eq(q.text[1]:find("item"), 6, "table centered by <center>") end
print(fails==0 and "CENTER OK" or fails.." falhas")
-- a table row barely taller than one line (icon margins) stays one line
do local _, q = page("<style>body{margin:0}td{padding:0}</style><table><tr><td><div style='height:21px'>a</div></td></tr><tr><td>b</td></tr></table>", 20)
eq(q.text[2]:sub(1,1), "b", "21px row is one line") end
print(fails==0 and "ROW21 OK" or fails.." falhas")
