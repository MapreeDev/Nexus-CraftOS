dofile("test/env.lua")
colors={} 
local d=os.getenv("ENG") or "src/nexus/engine"
local E=assert(loadfile(d.."/init.lua"))(d)
local fails=0
local function eq(a,b,m) if a~=b then fails=fails+1 print("FAILED "..m..": "..tostring(a).." ~= "..tostring(b)) end end
local function page(html,cols)
  local p=E.parse{html=html,entities=function(s) return s end,load=function() return {} end}
  local pg=E.render(p,{cols=cols or 40,rows=20}) local s=E.strip(pg,1,pg.h,function() end) for y=s.a,s.b do local _=s.text[y] end return pg,s -- rows are made when read
end
local function blocks(t) local n=0 for i=1,#(t or "") do local b=t:byte(i) if b>=128 and b<160 then n=n+1 end end return n end
local H="<style>body{margin:0}h1{margin:0;font-size:32px}p{margin:0}</style>"
-- big heading: two lines of blocks, the paragraph comes after
local pg,s=page(H.."<h1>Ol\225 mundo</h1><p>texto</p>")
eq(pg.h,3,"h1 takes 2 lines") eq(blocks(s.text[1])>3 and blocks(s.text[2])>3,true,"drawn with blocks") eq(s.text[3]:sub(1,5),"texto","p normal")
-- word that does not fit: normal text
pg,s=page(H.."<h1>Extraordinariamente</h1>",20)
eq(s.text[1]:sub(1,19),"Extraordinariamente","no space stays normal")
-- line break with the large width
pg=page(H.."<h1>abc def ghi</h1>",16) eq(pg.h,4,"breaks into two")
-- small font stays normal
pg,s=page("<style>body{margin:0}</style><p style='margin:0'>abc</p>") eq(s.text[1]:sub(1,3),"abc","normal")
-- ratio: cell 8x12, a 48px block is 4 lines
pg=page("<style>body{margin:0}</style><div style='height:48px;background:red'></div>") eq(pg.h,4,"celula 8x12")
print(fails==0 and "LAYOUT OK" or fails.." failures")
-- display:table without rows (figure with caption) does not squash the content into a 1-letter column
local function first(src) local _, q = page("<style>body{margin:0}</style>" .. src) return q.text[1] or "" end
eq(first("<div style='display:table'><div style='display:table-caption'>legenda</div></div>"):sub(1,7),"legenda","table caption")
-- ::before/::after with content, font-size:0 and align=center
eq(first("<style>p{margin:0}p::before{content:'a '}p::after{content:' c'}</style><p>b</p>"):sub(1,5),"a b c","pseudo with text")
eq(first("<div style='font-size:0'>some</div><div>fica</div>"):sub(1,4),"fica","font-size 0 does not show")
eq(first("<div align=center>meio</div>"):find("meio")>15,true,"align=center")
-- loose rows and cells in a block become a table
eq(first("<table style='display:block'><tr><td style='padding:0'>aa</td><td>bb</td></tr></table>"):find("aa.-bb")~=nil,true,"anonymous table")
-- clearfix via ::after: the parent contains the float
pg,s=page([[<style>body{margin:0}.f{float:left;width:100%;height:48px}.cw:after{content:"";display:block;clear:both}.r{border:1px solid red}</style><div class=cw><div class=f>a</div></div><div class=r>res</div>]])
local y for i=1,pg.h do if blocks(s.text[i])>0 then y=i break end end eq(y and y>=5,true,"clearfix contains the float (border on line "..tostring(y)..")")
print(fails==0 and "CLEARFIX OK" or fails.." failures")
pg,s=page([[<style>body{margin:0}td{padding:0}</style><table><tr><td valign=top>1.<td>a<br>b<br>c</tr></table>]])
eq((s.text[1] or ""):sub(1,2),"1.","valign=top")
print(fails==0 and "VALIGN OK" or fails.." failures")
-- heading font: lowercase, accents, 3 lines for very large headings
local function art(t) local _,s=page(H..t) return table.concat(s.text,"\n") end
eq(art("<h1>abc</h1>")~=art("<h1>ABC</h1>"),true,"lowercase has its own glyphs")
eq(art("<h1>e</h1>")~=art("<h1>\233</h1>"),true,"accent shows")
pg,s=page(H.."<h1 style='font-size:48px'>Ola</h1><p>texto</p>")
eq(pg.h,4,"48px takes 3 lines") eq(blocks(s.text[3])>0,true,"third line drawn")
pg=page(H.."<h1 style='font-size:48px'>Extraordinario</h1>",36) eq(pg.h,2,"no width for 3 lines uses the 2-line one")
print(fails==0 and "FONT OK" or fails.." failures")
-- table rows snap to the grid (Hacker News list)
pg,s=page("<style>body{margin:0}td{padding:0}</style><table><tr><td><div style='height:17px'>a</div></td></tr><tr><td>b</td></tr><tr style='height:5px'></tr><tr><td>c</td></tr></table>")
eq(pg.h,4,"table on the grid") eq(s.text[2]:sub(1,1),"b","no empty line in the middle of the item") eq(s.text[4]:sub(1,1),"c","spacer becomes 1 line")
-- legacy attributes: bgcolor and width
pg,s=page("<style>body{margin:0}td{padding:0}</style><table width='50%' bgcolor='#ff0000'><tr><td>x</td></tr></table>",20)
eq(s.bg[1]:sub(10,10)==s.bg[1]:sub(1,1) and s.bg[1]:sub(11,11)~=s.bg[1]:sub(1,1),true,"bgcolor and width")
-- img with srcset only
local seen
local p=E.parse{html="<img srcset='a.jpg 540w, b.jpg 810w' width=80 height=48>",entities=function(x) return x end,load=function() return {} end}
E.strip(E.render(p,{cols=20,rows=20}),1,4,function(b) seen=b.src end) eq(seen,"a.jpg","srcset")
-- mask unsupported: no black square; the label shows
pg,s=page("<style>body{margin:0}span{display:block;width:80px;height:12px;background:#000;-webkit-mask:url(a.png)}</style><span aria-label=Meta></span>",20)
eq(s.text[1]:sub(1,4),"Meta","mask label") eq(s.pal[tonumber(s.bg[1]:sub(8,8),16)+1]==0,false,"no black block")
-- button: the text sits in the middle of the box
for _,h in ipairs{48,60} do
  pg,s=page("<style>body{margin:0}a{display:flex;align-items:center;justify-content:center;background:#f00;height:"..h.."px;width:160px}</style><a>ok</a><p style='margin:0'>fim</p>",20)
  local first,last,text for y=1,pg.h do local red=s.pal[tonumber(s.bg[y]:sub(2,2),16)+1]==0xff0000 if red then first=first or y last=y end if s.text[y]:find("ok") then text=y end end
  eq(text-first,last-text,"button of "..h.."px centered ("..tostring(first).." "..tostring(text).." "..tostring(last)..")")
end
-- rounded corners use the sub-points
pg,s=page("<style>body{margin:0}div{background:#f00;border-radius:12px;height:36px;width:80px}</style><div></div>",20)
eq(blocks(s.text[1]:sub(1,1)),1,"rounded corner") eq(blocks(s.text[1]:sub(5,5)),0,"smooth middle") eq(blocks(s.text[2]:sub(1,1)),0,"smooth side")
-- single-line field: visible box, with the example text
pg,s=page("<style>body{margin:0}</style><input placeholder=Busca>",30)
eq(s.text[1]:sub(1,5),"Busca","placeholder") eq(s.bg[1]:sub(1,1)~=s.bg[1]:sub(30,30),true,"field has a background")
-- unreadable logo becomes the alt text
p=E.parse{html="<style>body{margin:0}</style><img alt='Logo' src=l.svg width=80 height=24>",entities=function(x) return x end,load=function() return {} end}
pg=E.render(p,{cols=20,rows=20})
local a,px={},{} for i=1,20*6 do a[i]=0.4 px[i]=0 end
s=E.strip(pg,1,2,function(_,_,_,tw,th) return {w=tw,h=th,px=px,a=a,exact=true} end)
eq((s.text[1]..s.text[2]):find("Logo")~=nil,true,"alt in place of the blur")
-- aspect box: height:0 with percentage padding still has height
pg=page("<style>*{box-sizing:border-box}body{margin:0}div{height:0;padding-top:50%;background:#000}</style><div></div>",20)
eq(pg.h,7,"padding greater than height")
-- tall icon in a table row does not create an empty line
pg,s=page("<style>body{margin:0}td{padding:0}</style><table><tr><td><div style='width:8px;height:10px;margin:3px 0 6px'></div></td><td>titulo</td></tr><tr><td></td><td>sub</td></tr></table>")
eq(s.text[2]:find("sub")~=nil,true,"no empty line")
-- one-line button with border does not strike through the text
pg,s=page("<style>body{margin:0}button{height:14px;border:1px solid #888;background:#eee}</style><button>Ir</button>",20)
eq(blocks(s.text[1]),0,"no strokes")
-- image with height:100% inside a box with height
p=E.parse{html="<style>body{margin:0}div{height:96px}img{width:100%;height:100%}</style><div><img src=a.jpg></div>",entities=function(x) return x end,load=function() return {} end}
local ih E.strip(E.render(p,{cols=20,rows=20}),1,8,function(_,_,h) ih=h end) eq(ih,96,"image height in line")
-- absolute badge and price on the same line do not overlap (our font is wider)
pg,s=page("<style>body{margin:0}div{position:relative;height:24px;width:160px}span{position:absolute;top:0;font-size:8px;white-space:nowrap}.a{left:96px}.b{right:0}</style><div><span class=a>Aberto</span><span class=b>R$ 800,00</span></div>",20)
eq(s.text[1]:find("Aberto R$ 800,00",1,true)~=nil,true,"badge before the price: "..s.text[1])
-- gradient stop with calc() and "0": hard cut, no fade (MediaWiki tabs)
pg,s=page("<style>body{margin:0}div{height:24px;width:160px;background:linear-gradient(to right,#f00 calc(100% - 40px),transparent 0)}</style><div></div>",20)
local function red(x) return s.pal[tonumber(s.bg[1]:sub(x,x),16)+1]==0xff0000 end
eq(red(1) and red(8) and red(15),true,"solid color up to the cut") eq(red(16) or red(20),false,"nothing after the cut")
print(fails==0 and "LOOK OK" or fails.." failures")
-- link/button with only a mask icon (which we do not draw) shows the hidden name
local I="<style>body{margin:0}.i{display:inline-block;width:20px;height:20px;background:#000;mask-image:url(x.svg)}.h{position:absolute;clip:rect(1px,1px,1px,1px)}</style>"
eq(first(I.."<a href=/s title=Pesquisar><span class=i></span>\n <span class=h>Busca</span></a>"):sub(1,5),"Busca","icon: hidden text")
eq(first(I.."<a href=/s title=Pesquisar><span class=i></span></a>"):sub(1,9),"Pesquisar","icon: title")
eq(first(I.."<a href=/s title=Pesquisar><span class=i></span>ir</a>"):find("Pesquisar"),nil,"with visible text stays as is")
eq(first(I.."<a href=/s title=Pesquisar><span class=i></span><span style=display:none>oculto</span><script>x()</script></a>"):sub(1,9),"Pesquisar","icon: no display:none")
print(fails==0 and "ICON OK" or fails.." failures")
-- heading: the CSS line height applies, as in the browser (the decoration below it does not move up)
do
  local H2 = "<style>body{margin:0;line-height:1.5}h1{margin:0;font-size:32px}p{margin:0}</style>"
  local pg, s = page(H2 .. "<h1>Ola</h1><p>texto</p>")
  eq(pg.h, 5, "h1 with inherited line-height 1.5 takes 48px") eq(s.text[5]:sub(1, 5), "texto", "p after")
  eq(blocks(s.text[2]) > 3 and blocks(s.text[3]) > 3, true, "letters in the middle of the line")
  pg = page(H2 .. "<h1 style='line-height:4.5rem'>Ola</h1>") eq(pg.h, 6, "em rem")
  pg = page(H2 .. "<h1 style='font:32px/200% serif'>Ola</h1>") eq(pg.h, 6, "font shorthand")
  pg = page(H2 .. "<h1 style='line-height:1'>Ola</h1>") eq(pg.h, 3, "never smaller than the glyphs (32px)")
  pg, s = page(H2 .. "<p>um</p><p>dois</p>") eq(s.text[2]:sub(1, 4), "dois", "plain text is still one letter per line")
  print(fails == 0 and "HEIGHT OK" or fails .. " failures")
end
-- single-line field with no border or background (DuckDuckGo search on a narrow screen): it painted the whole page black
do
  local ok, _, s = pcall(page, "<style>body{margin:0}input{border:0;background:transparent;padding:0;height:12px}</style><input value=busca><div>depois</div>")
  eq(ok, true, "field without border paints")
  eq(ok and s.text[2]:sub(1, 6), "depois", "the rest shows")
  print(fails == 0 and "FIELD NO BORDER OK" or fails .. " failures")
end
-- grid: min-content/max-content do not stretch with the leftover space (GitHub issues side list)
do local function first(src) local _, q = page("<style>body{margin:0}</style>" .. src, 40) return q.text[1] end
eq(first([[<div style='display:grid;grid-template-columns:min-content min-content minmax(0,auto);width:320px'><span style='grid-column:2'>*</span><span style='grid-column:3'>abc</span></div>]]):sub(1,4),"*abc","min-content does not stretch")
eq(first([[<div style='display:grid;grid-template-columns:max-content auto;width:320px'><span>ab</span><span>cd</span></div>]]):sub(1,4),"abcd","max-content does not stretch")
eq(first([[<div style='display:grid;grid-template-columns:min-content auto;width:320px'><span>ab cd</span><span>e</span></div>]]):sub(1,3),"abe","min-content stays at the shortest word") end
print(fails==0 and "GRID OK" or fails.." failures")
-- grid item with min-width:0 does not widen the auto column (react.dev on a narrow screen)
do local _, q = page([[<style>body{margin:0}pre{margin:0}</style><div style='display:grid;grid-template-columns:auto'><main style='min-width:0'><p style='margin:0'>um dois tres quatro</p><pre style='overflow:auto'>xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx</pre></main></div>]], 12)
eq(q.text[2]:sub(1,6),"quatro","min-width:0 lets it wrap") end
print(fails==0 and "MINW OK" or fails.." failures")
-- minmax(0,..) does not ask for the content width nor overflow the screen (Tailwind grid-cols-N)
do local _, q = page([[<style>body{margin:0}</style><div style='display:grid'><section><div style='display:grid;grid-template-columns:repeat(1,minmax(0,1fr))'><div style='white-space:nowrap;overflow:hidden'>xxxxxxxxxxxxxxxxxxxxxxxxxxxxxx</div></div><p style='margin:0'>um dois tres quatro</p></section></div>]], 12)
eq(q.text[3]:sub(1,6),"quatro","1fr with minimum 0 does not widen the parent")
_, q = page([[<style>body{margin:0}p{margin:0}</style><div style='display:grid;grid-template-columns:minmax(0,600px)'><p>um dois tres quatro</p></div>]], 12)
eq(q.text[2]:sub(1,6),"quatro","minmax(0,600px) shrinks to the screen") end
print(fails==0 and "MINMAX OK" or fails.." failures")
-- counter (18px pill) stays on the tab text line, not rising
do local _, q = page([[<style>body{margin:0}</style><div style='height:128px'></div><div style='display:flex;align-items:center;height:32px'><span>Issues </span><span style='display:inline-block;font-size:12px;line-height:12px;padding:2px 6px;border:1px solid red;border-radius:9px;background:#ddd'>118</span></div>]], 30)
local a, b for y, t in ipairs(q.text) do if t:find("Issues") then a = y end if t:find("118") then b = y end end
eq(b, a, "counter on the tab line") eq(q.bg[a]:find("[^"..q.bg[a]:sub(30,30).."]") ~= nil, true, "pill background on the text line") end
print(fails==0 and "PILL OK" or fails.." failures")
-- SVG as photo reports its size (README badges without width/height)
do local im = E.decode('<svg xmlns="http://www.w3.org/2000/svg" width="126.5" height="28"><rect width="126.5" height="28" fill="#333"/></svg>', 96, 64, 24, 16, {0,0,0,1})
eq(im.nw, 127, "SVG width") eq(im.nh, 28, "SVG height")
im = E.decode('<svg width="100%" height="28" viewBox="0 0 10 10"><rect width="10" height="10"/></svg>', 96, 64, 24, 16, {0,0,0,1})
eq(im.nw, nil, "no px size does not invent one") end
print(fails==0 and "SVGSIZE OK" or fails.." failures")
-- line with a 28px box becomes whole lines: rows of badges stay equal
do local _, q = page([[<style>body{margin:0}p{margin:0}</style><p><img width=64 height=28> <img width=64 height=28> <img width=64 height=28> <img width=64 height=28></p><p>fim</p>]], 17)
eq(q.text[5]:sub(1,3),"fim","two rows of 28px are 4 lines") end
print(fails==0 and "ROW OK" or fails.." failures")
-- one-line button does not become a point: rounded corners only with 2 or more lines
do local _, q = page([[<style>body{margin:0}div{background:#f00;border-radius:6px;height:12px;width:80px}</style><div></div>]], 20)
eq(blocks(q.text[1]),0,"one line stays straight") end
print(fails==0 and "TIP OK" or fails.." failures")
-- button with transparent border gets no gray background
do local _, q = page([[<style>body{margin:0;background:#fff}a{display:inline-block;border:1px solid #fff0;padding:0 8px}</style><a href=x>Tags</a>]], 20)
eq(q.bg[1]:sub(1,1), q.bg[1]:sub(20,20), "background same as the page") end
print(fails==0 and "TRANSPARENT OK" or fails.." failures")
-- 24px h2 (README, articles) comes out bigger than the text
do local _, q = page("<style>body{margin:0}h2{margin:0;font-size:24px}</style><h2>Tech</h2>", 20)
eq(blocks(q.text[1]) > 0, true, "h2 in blocks") end
print(fails==0 and "H2 OK" or fails.." failures")
-- round avatar with border gets no square frame
do local _, q = page([[<style>body{margin:0}img{display:block;border-radius:50%;border:1px solid red}</style><img width=80 height=72>]], 20)
local n = 0 for y = 2, 5 do n = n + blocks(q.text[y]:sub(1,1)) end eq(n, 0, "no stroke on the side") end
print(fails==0 and "AVATAR OK" or fails.." failures")
-- field with a 2-line frame and text in one of them becomes 1 line (the border does not cross the text)
do local _, q = page([[<style>body{margin:0}.g{height:21px}.w{display:flex;box-sizing:border-box;height:32px;border:1px solid red;align-items:center;width:160px}</style><div class=g></div><div class=w><span>Go to file</span></div>]], 30)
local y for i, t in ipairs(q.text) do if t:find("Go to") then y = i end end
eq(blocks(q.text[y - 1] or "") + blocks(q.text[y + 1] or ""), 0, "no piece of border outside the text line") eq(blocks(q.text[y]) <= 2, true, "no stroke between the letters") end
print(fails==0 and "FRAME OK" or fails.." failures")
-- active tab: the absolute 2px ::after is the underline, not a film
do local _, q = page([[<style>body{margin:0}a{position:relative;display:inline-block;height:24px;width:80px}a::after{content:"";position:absolute;left:0;right:0;bottom:-6px;height:2px;background:#fd8c73}</style><a>Code</a>]], 20)
eq(blocks(q.text[3] or "") >= 8, true, "stroke under the tab") end
print(fails==0 and "TAB OK" or fails.." failures")
-- stroke on the bottom edge of a clipping box (tab bar with overflow hidden) stays visible
do local _, q = page([[<style>body{margin:0}nav{height:48px;overflow:hidden}div{height:46px}hr{margin:0;border:0;height:2px;background:#fd8c73}</style><nav><div></div><hr></nav>]], 20)
eq(blocks(q.text[4] or ""), 20, "stroke on the last line of the box") end
print(fails==0 and "CUT OK" or fails.." failures")
-- a background image never asks the browser to rebuild the page: its stand-in node already has a ratio
do local got
local p = E.parse{html = "<style>div{width:80px;height:24px;background:url(a.svg) no-repeat}</style><div></div>", entities = function(s) return s end, load = function() return {} end}
E.strip(E.render(p, {cols = 20, rows = 10}), 1, 4, function(b) got = b end)
eq(got and got.n.attrs.nxratio ~= nil, true, "background stand-in has a ratio") end
print(fails==0 and "BGRATIO OK" or fails.." failures")
-- 24px text that is not a heading stays plain
do local _, q = page("<style>body{margin:0}div{font-size:24px}</style><div>Milk</div>", 20)
eq(q.text[1]:sub(1,4), "Milk", "24px body text stays plain") end
print(fails==0 and "PLAIN24 OK" or fails.." failures")
-- <center> also centers a narrow table (Hacker News)
do local _, q = page("<style>body{margin:0}td{padding:0}</style><center><table style='width:80px'><tr><td style='text-align:left'>item</td></tr></table></center>", 20)
eq(q.text[1]:find("item"), 6, "table centered by <center>") end
print(fails==0 and "CENTER OK" or fails.." failures")
-- a table row barely taller than one line (icon margins) stays one line
do local _, q = page("<style>body{margin:0}td{padding:0}</style><table><tr><td><div style='height:21px'>a</div></td></tr><tr><td>b</td></tr></table>", 20)
eq(q.text[2]:sub(1,1), "b", "21px row is one line") end
print(fails==0 and "ROW21 OK" or fails.." failures")
-- auto margins of a flex item taller than its line take no space: the top stays in view
do local _, q = page("<style>body{margin:0}</style><div style='display:flex;height:24px;align-items:flex-start'><div style='margin:auto 0'><p style='margin:0'>one</p><p style='margin:0'>two</p><p style='margin:0'>three</p><p style='margin:0'>4</p><p style='margin:0'>5</p><p style='margin:0'>6</p></div></div>", 20)
eq(q.text[1]:sub(1,3), "one", "tall item with auto margins") end
print(fails==0 and "AUTOMARGIN OK" or fails.." failures")
