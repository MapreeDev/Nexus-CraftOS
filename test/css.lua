local E="src/nexus/engine/"
local V=dofile(E.."value.lua") local D=dofile(E.."dom.lua") local C=dofile(E.."css.lua")(V)
local fails=0
local function eq(a,b,m) if a~=b then fails=fails+1 print("FAILED "..m..": "..tostring(a).." ~= "..tostring(b)) end end
local function run(html,css)
  local root,sheets,title,cl,ids=D.parse(html,function(s) return s end)
  local tags={html=true} local function walk(n) local s={} for _,c in ipairs(n.children) do if c.tag then tags[c.tag]=true s[#s+1]=c c.sib=s c.idx=#s walk(c) end end end walk(root)
  local bk=C.book({classes=cl,ids=ids,tags=tags}) C.add(bk,css)
  local by={}
  local function st(n,pd,pv) for _,c in ipairs(n.children) do if c.tag then local d,v=C.compute(bk,c,pd,pv) if c.attrs.id then by[c.attrs.id]=d end st(c,d,v) end end end
  st(root,{fs=16},{}) return by,bk
end
local by,bk=run([[<html><body class="dark a"><div id=x class="p-4 md:flex w-[calc(100%-1rem)]" style="color:red"><p id=y class="t b">oi<p id=z class=t>oi</div><ul id=u><li id=l1><li id=l2><li id=l3></ul>]],[[
@layer base,util; .p-4{padding:calc(var(--sp)*4)} :root{--sp:.25rem;--c:#fff}
@layer util{.t{color:var(--c)} .b{color:blue}} @layer base{.t{color:green!important;margin:1px 2px}}
.unusedrule{color:red} .md\:flex{display:none} @media (width>=40rem){.md\:flex{display:flex}}
.w-\[calc\(100\%-1rem\)\]{width:calc(100% - 1rem)}
#z:is(.dark *){border:1px solid var(--none,red)} #y:not(:last-child){top:3px} #l2:nth-child(2n){left:1px} li:last-child{left:9px} li:hover{left:5px}
#x{display:block; &:where(.p-4){float:left} @media (max-width:300px){clear:both}}
@property --k{syntax:"*";inherits:false;initial-value:solid} #x{--k:dashed;border-style:var(--k)} #y{border-style:var(--k)}
]])
eq(by.x["padding-left"],"calc(.25rem*4)","var in calc") eq(by.x.width,"calc(100% - 1rem)","escaped class")
eq(by.x.display,"block","media") eq(by.x.float,"left","nested") eq(by.x.clear,"both","nested media") eq(by.x.color,"red","inline")
eq(by.y.color,"green","important in layer") eq(by.y["margin-left"],"2px","shorthand") eq(by.y.top,"3px","not last-child")
eq(by.z["border-top-color"],"red","var fallback") eq(by.z.top,nil,"last-child") eq(by.l2.left,"1px","nth-child") eq(by.l3.left,"9px","last") eq(by.l1.left,nil,"hover")
eq(by.x["border-top-style"],"dashed","own var") eq(by.y["border-top-style"],"solid","@property without inheritance")
eq(V.len("calc(.25rem*4)"),16,"calc without spaces")
print(fails==0 and "CSS OK" or fails.." failures", "rules kept", bk.count)
do
  local by=run([[<html><body><ul class=a><li id=p1 class=x>a<li id=p2 class=x>b<li id=p3 class=x style="color:red">c</ul><ul class=b><li id=p4 class=x>d</ul><div><p id=q>e</p></div></html>]],
    ".a li{color:blue} ul.b>.x{color:green} .a ~ div p{left:1px} .b ~ div p{top:2px} .a + .b + div p{right:3px} li:first-child{margin:1px}")
  local f=fails
  eq(by.p2.color,"blue","descendant") eq(by.p3.color,"red","inline does not share") eq(by.p4.color,"green","another parent")
  eq(by.q.left,"1px","~ later rises") eq(by.q.top,"2px","~ 2") eq(by.q.right,"3px","+ +") eq(by.p1["margin-top"],"1px","first") eq(by.p2["margin-top"],nil,"no first")
  local by2=run("<html><body><ul><li id=m1 class=x>a<li id=m2 class=x>b</ul>","li{color:blue}")
  eq(by2.m1==by2.m2,true,"equal siblings share the style")
  print(fails==f and "SHARE OK" or "SHARE FAILED")
end
do
  local by,bk=run('<html><body><p id=a data-m=escuro data-n>x</p><p id=b>y</p>', '[data-m=escuro]{left:1px} [data-n]::before{content:"n"} [data-m]{top:2px}')
  local f=fails
  eq(by.a.left,"1px","attribute with value") eq(by.a.top,"2px","atributo") eq(by.b.left,nil,"without the attribute")
  eq(#bk.any,0,"attribute rule is not tested on every element")
  print(fails==f and "ATTRIBUTE OK" or "ATTRIBUTE FAILED")
end
