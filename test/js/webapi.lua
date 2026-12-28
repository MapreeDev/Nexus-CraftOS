-- Web APIs (src/nexus/js/webapi.lua): each case runs in a <script> of the simulated page
-- and reports the result through the address it requests; "ok" when it behaves like a browser
_ENV = _ENV or _G
if jit then jit.off() end
dofile("test/sim.lua")
local cases = {
  {"Intl comes from the engine", "t(typeof Intl.Collator==='function'&&typeof Intl.PluralRules==='function'&&new Intl.NumberFormat('pt-BR').format(1234.5)==='1.234,5')"},
  {"performance marks", "performance.mark('a');performance.mark('b');const m=performance.measure('m','a','b');t(m.entryType==='measure'&&performance.getEntriesByName('a')[0].entryType==='mark'&&performance.getEntriesByType('mark').length===2&&performance.getEntries().length===3&&performance.timing.navigationStart>0&&(performance.clearMarks(),performance.getEntriesByType('mark').length===0)&&performance.now()>=0)"},
  {"url in <a>", "const a=document.createElement('a');a.href='https://u@H.test:8/p/q?x=1#h';t([a.protocol,a.host,a.hostname,a.port,a.pathname,a.search,a.hash,a.origin].join()==='https:,h.test:8,h.test,8,/p/q,?x=1,#h,https://h.test:8');"},
  {"relative url in <a>", "const a=document.createElement('a');a.href='/x?q=1#h';t(a.pathname==='/x'&&a.hostname==='exemplo.test'&&a.search==='?q=1'&&a.hash==='#h')"},
  {"document", "const d=document;t(d.visibilityState==='visible'&&d.hidden===false&&d.referrer===''&&d.domain==='exemplo.test'&&d.hasFocus()&&typeof d.readyState==='string'&&d.createElement('p').hidden===false)"},
  {"window", "print();stop();t(getSelection().toString()===''&&getSelection().rangeCount===0&&typeof open==='function')"},
  {"DOMException", "const e=new DOMException('x','AbortError');reportError(e);t(e.name==='AbortError'&&e.message==='x'&&e.code===20&&e instanceof Error&&e instanceof DOMException&&DOMException.ABORT_ERR===20)"},
  {"Image", "const i=new Image(3,4);t(i.tagName==='IMG'&&i.getAttribute('width')==='3'&&i instanceof HTMLImageElement)"},
  {"attributes", "const d=document.createElement('div');d.id='a';d.className='b';t(d.attributes.length===2&&d.attributes[1].name==='id'&&d.attributes.getNamedItem('class').value==='b'&&d.getAttributeNames().join()==='class,id'&&d.namespaceURI==='http://www.w3.org/1999/xhtml'&&d.getRootNode()===d&&!d.isConnected&&document.body.isConnected&&d.ownerDocument===document&&document.body.getRootNode()===document)"},
  {"attachShadow", "const a=document.createElement('next-x'),d=document.createElement('div');const r=a.attachShadow({mode:'open'});r.appendChild(d);document.body.append(a);let twice=0;try{a.attachShadow({mode:'open'})}catch(e){twice=1}t(document.getElementsByTagName('next-x')[0].shadowRoot.childNodes[0]===d&&r.host===a&&twice===1&&a.childNodes.length===0&&!document.body.shadowRoot)"},
  {"BigInt", "let bad=0;try{BigInt(1.5)}catch(e){bad++}try{BigInt('x')}catch(e){bad++}t(BigInt('12')==12&&BigInt(0)===BigInt('0')&&BigInt('-9')<BigInt(3)&&bad===2)"},
  {"getTotalLength", "document.body.insertAdjacentHTML('beforeend','<svg><path id=pt d=\"M0 0H30V40\"/><path id=pq d=\"M0 0C0 50 100 50 100 0\"/></svg>');const p=document.querySelector('#pt'),q=document.querySelector('#pq');const c=p.getPointAtLength(50),n=q.getTotalLength();t(Math.abs(p.getTotalLength()-70)<.01&&Math.abs(c.x-30)<.01&&Math.abs(c.y-20)<.01&&n>125&&n<140)"},
  {"live attributes", "const d=document.createElement('div');d.id='a';d.className='b';d.title='c';const l=d.attributes;let n=0;for(;l.length&&n<9;n++)d.removeAttributeNode(l[0]);const x=document.createAttribute('role');x.value='menu';d.setAttributeNode(x);t(n===3&&!d.id&&!d.hasAttribute('title')&&l.length===1&&d.getAttributeNode('role').value==='menu'&&d.getAttributeNode('nada')===null)"},
  {"Blob", "const b=new Blob(['ab',new Blob(['c'])],{type:'text/plain'});b.slice(1).text().then(s=>t(b.size===3&&s==='bc'&&b.type==='text/plain'))"},
  {"FileReader", "const r=new FileReader();r.onload=()=>t(r.result==='data:text/plain;base64,YWI=');r.readAsDataURL(new Blob(['ab'],{type:'text/plain'}))"},
  {"form fields by name", "const f=document.createElement('form');f.innerHTML='<input name=email value=a><input id=senha type=password><button name=b>';document.body.append(f);t(f.email.value==='a'&&f.elements.email===f.email&&f.elements.namedItem('senha')===f.senha&&f.elements.length===3&&f.nada===undefined&&f.elements.namedItem('nada')===null&&f.action!==undefined)"},
  {"localStorage quota", "localStorage.setItem('a','1');let e;try{localStorage.setItem('g','x'.repeat(300000))}catch(x){e=x}localStorage.setItem('b','2');t(e&&e.name==='QuotaExceededError'&&e.code===22&&localStorage.getItem('g')===null&&localStorage.getItem('b')==='2')"},
  {"FormData", "const f=new FormData();f.append('a','1');f.append('a','2');f.set('a','3');const h=document.createElement('form');h.innerHTML='<input name=q value=v><input type=checkbox name=c><input type=submit name=s>';t(f.getAll('a').join()==='3'&&JSON.stringify([...new FormData(h)])==='[[\"q\",\"v\"]]')"},
  {"Response", "const r=new Response('{\"a\":1}',{status:201});r.clone().json().then(o=>t(o.a===1&&r.ok&&r.status===201&&r.headers.get('content-type').startsWith('text/plain')))"},
  {"fetch in parts", "fetch('https://exemplo.test/grande?x#f').then(async r=>{const head=r.headers.get('content-type')==='text/html'&&r.url.endsWith('/grande?x#f')===false&&r.url.includes('/grande')&&r.redirected===false&&r instanceof Response;const rd=r.body.getReader(),d=new TextDecoder();let s='',n=0,p;while(!(p=await rd.read()).done){n++;s+=d.decode(p.value,{stream:true})}t(head&&n===3&&s.length===40000&&r.bodyUsed)}).catch(e=>say(String(e)))"},
  {"ReadableStream", "(async()=>{let n=0,why;const s=new ReadableStream({pull(c){c.enqueue(++n);if(n===3)c.close()}});const [a,b]=s.tee();let x='',y='';for await(const v of a)x+=v;for await(const v of b)y+=v;const c=new ReadableStream({cancel(r){why=r}});const rd=c.getReader();await rd.cancel('z');const e=new ReadableStream({start(c){c.error(new Error('ruim'))}});let m;try{await e.getReader().read()}catch(err){m=err.message}t(x==='123'&&y==='123'&&why==='z'&&(await rd.read()).done&&m==='ruim')})().catch(e=>say(String(e)))"},
  {"TransformStream", "(async()=>{const src=new ReadableStream({start(c){c.enqueue(new TextEncoder().encode('ab'));c.enqueue(new TextEncoder().encode('cd'));c.close()}});const up=new TransformStream({transform(v,c){c.enqueue(v.toUpperCase())},flush(c){c.enqueue('!')}});let s='';for await(const v of src.pipeThrough(new TextDecoderStream()).pipeThrough(up))s+=v;const r=new Response(new ReadableStream({start(c){c.enqueue(new TextEncoder().encode('{\"a\":1}'));c.close()}}));t(s==='ABCD!'&&(await r.json()).a===1)})().catch(e=>say(String(e)))"},
  {"createEvent", "let n=0;document.addEventListener('x',e=>{n=e.detail});const e=document.createEvent('CustomEvent');e.initCustomEvent('x',true,false,7);document.dispatchEvent(e);const f=document.createEvent('Events');f.initEvent('y',true,true);t(n===7&&f.type==='y'&&f.cancelable)"},
  {"TreeWalker", "const d=document.createElement('div');d.innerHTML='<p>a<b>c</b></p><i>d</i>';const w=document.createTreeWalker(d,NodeFilter.SHOW_ELEMENT);const s=[];while(w.nextNode())s.push(w.currentNode.tagName);const x=document.createNodeIterator(d,NodeFilter.SHOW_TEXT);let u='',n;while(n=x.nextNode())u+=n.data;const r=document.createTreeWalker(d,1,{acceptNode:e=>e.tagName==='P'?NodeFilter.FILTER_REJECT:1});t(s.join()==='P,B,I'&&u==='acd'&&r.nextNode().tagName==='I')"},
  {"MutationObserver", "const d=document.createElement('div');document.body.append(d);let got=[];const m=new MutationObserver(r=>got.push(...r));m.observe(d,{childList:true,attributes:true,characterData:true,subtree:true,attributeOldValue:true});const p=document.createElement('p');p.textContent='a';d.append(p);d.id='z';queueMicrotask(()=>queueMicrotask(()=>{p.firstChild.data='b';setTimeout(()=>{const k=got.map(r=>r.type).sort().join();m.disconnect();d.id='w';setTimeout(()=>t(k==='attributes,characterData,childList'&&got.length===3&&got.find(r=>r.type==='childList').addedNodes[0]===p),0)},0)}))"},
  {"MutationObserver over deliveries", "const d=document.createElement('div');d.innerHTML='<ul><li>a</li></ul><ol></ol>';document.body.append(d);const got=[];const m=new MutationObserver(r=>got.push(r.map(x=>[x.type,x.target.tagName,x.addedNodes.length,x.removedNodes.length,x.attributeName,x.oldValue].join(':')).join('|')));m.observe(d,{childList:true,attributes:true,subtree:true,attributeOldValue:true,characterData:true,characterDataOldValue:true});const li=d.querySelector('li'),ol=d.querySelector('ol');const steps=[()=>{li.className='x'},()=>{li.className='y';li.firstChild.data='b'},()=>{ol.append(li)},()=>{li.removeAttribute('class');li.textContent='c';ol.append(document.createElement('li'))},()=>{ol.lastChild.title='t'}];const next=()=>{const f=steps.shift();if(!f)return t(got.join(';')==='attributes:LI:0:0:class:;attributes:LI:0:0:class:x|characterData::0:0::a;childList:UL:0:1::|childList:OL:1:0::;childList:OL:1:0::|attributes:LI:0:0:class:y|childList:LI:1:1::;attributes:LI:0:0:title:')||say(got.join(';'));f();setTimeout(next,0)};next()"},
  {"IntersectionObserver", "new IntersectionObserver((e,o)=>{o.disconnect();t(e[0].isIntersecting&&e[0].target===document.body)}).observe(document.body)"},
  {"ResizeObserver", "new ResizeObserver(e=>t(typeof e[0].contentRect.width==='number')).observe(document.body)"},
  {"idle, XHR, WeakRef", "const o={};const id=requestIdleCallback(()=>{});cancelIdleCallback(id);new FinalizationRegistry(()=>{}).register(o,1);new PerformanceObserver(()=>{}).observe({});const x=new XMLHttpRequest();let sync=true;x.onload=()=>t(!sync&&x.readyState===XMLHttpRequest.DONE&&new WeakRef(o).deref()===o);x.open('GET','https://exemplo.test/a');x.send();sync=false"},
  {"Iterator", "function*g(){yield 1;yield 2;yield 3};t([1,2].values().map(x=>x*2).toArray().join()==='2,4'&&g().filter(x=>x>1).take(1).toArray().join()==='2'&&g().drop(1).flatMap(x=>[x,x]).toArray().join()==='2,2,3,3'&&g().some(x=>x===2)&&g().every(x=>x>0)&&g().find(x=>x>1)===2&&g().reduce((a,b)=>a+b)===6&&Iterator.from([4]).toArray()[0]===4&&new Set([1]).values().map(x=>x+1).toArray()[0]===2&&(()=>{let s=0;g().forEach(x=>s+=x);return s===6})()&&g() instanceof Iterator)"},
  {"eval", "window.zz=1;const i=eval;t(eval('1+2')===3&&i('var yy=zz+1; yy')===2&&window.yy===2&&eval('({a:1})').a===1&&eval(5)===5&&eval('if(1){}')===undefined&&(()=>{try{eval('(')}catch(e){return e instanceof SyntaxError}})())"},
  {"on demand, microtasks do not help", "let o='';Promise.resolve().then(()=>o+='m');new Blob([]);o+='s';setTimeout(()=>t(o==='sm'),0)"},
  {"selectors in long lists", "const u=document.createElement('ul');u.innerHTML='<li class=a>1</li>x<li>2</li><li class=a><b></b><i></i></li><li>4</li>';document.body.append(u);const q=s=>[...u.querySelectorAll(s)].map(e=>e.tagName+[...u.querySelectorAll('li')].indexOf(e.closest('li'))).join();const got=[q('li:nth-child(2)'),q('li.a ~ li'),q('li.a + li'),q('b + i'),q('li:last-child'),q('li.a b, li:first-child')].join(';');u.remove();t(got==='LI1;LI1,LI2,LI3;LI1,LI3;I2;LI3;LI0,B2')"},
  {"client rects", "const p=document.querySelector('p'),d=document.createElement('div');setTimeout(()=>{const r=p.getClientRects();t(r.length===1&&r[0].width>0&&r.item(0)===r[0]&&r.item(1)===null&&d.getClientRects().length===0)},300)"},
  {"inserted script", "const s=document.createElement('script');s.src='/extra.js';s.onload=()=>t(window.extra==='/extra.js'&&document.currentScript===null);s.onerror=()=>say('error');document.body.appendChild(s)"},
  {"inserted script that fails", "const s=document.createElement('script');s.src='/missing.js';s.addEventListener('error',()=>t(true));s.onload=()=>say('load');document.body.appendChild(s)"},
  {"script from innerHTML", "const d=document.createElement('div');d.innerHTML='<script src=/never.js></scr'+'ipt>';document.body.appendChild(d);setTimeout(()=>t(!window.never),500)"},
  {"inserted stylesheet", "const e=document.createElement('em'),l=document.createElement('link');document.body.append(e);l.rel='stylesheet';l.href='/extra.css';l.onload=()=>t(getComputedStyle(e).display==='none');l.onerror=()=>say('error');document.body.appendChild(l)"},
  {"layout on demand", "setTimeout(()=>{const d=document.createElement('div');d.innerHTML='<p>abc</p>';document.body.append(d);t(d.offsetWidth>0&&d.firstChild.getBoundingClientRect().height>0)},400)"},
  {"open navigates", "setTimeout(()=>open('/nova'),2000);t(true)"},
}
local html, got = {"<body><p>x</p>"}, {}
for i, c in ipairs(cases) do
  html[#html + 1] = "<script>(()=>{const say=(s)=>fetch('https://r.test/" .. i .. "/'+encodeURIComponent(s));" ..
    "const t=(v)=>say(v?'ok':'wrong');try{" .. c[2] .. "}catch(e){say(String(e))}})()</script>"
end
local went
http.get = function(o)
  local i, s = o.url:match("^https://r%.test/(%d+)/(.*)")
  if i then got[tonumber(i)] = s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end) end
  if o.url:find("/nova") then went = true end
  if o.url:find("/never.js") then got.never = true end
  local extra = o.url:find("/extra%.js") and "window.extra=document.currentScript.getAttribute('src')" or o.url:find("/extra%.css") and "em{display:none}"
  local b = extra or o.url:find("/grande") and ("x"):rep(40000) or (i or o.url ~= "https://exemplo.test/") and "" or table.concat(html)
  return {getResponseHeaders = function() return {["Content-Type"] = "text/html"} end, readAll = function() return b end,
    getResponseCode = function() return o.url:find("/missing%.js") and 404 or 200 end, close = function() end}
end
MON, MONS.right = nil, nil
-- the cases wait in real time (up to 2 s): a number of idle rounds would run out first on a fast machine
local limit = os.clock() + 30
local function finished()
  for i in ipairs(cases) do if not got[i] then return false end end
  return went
end
function IDLE()
  if #Q > 0 then return table.remove(Q, 1) end
  if not finished() and os.clock() < limit then return {"nada"} end
end
assert(loadfile("/nexus/web.lua"))("https://exemplo.test/")
local bad = 0
for i, c in ipairs(cases) do
  if got[i] ~= "ok" then bad = bad + 1 print("FAIL " .. c[1] .. ": " .. tostring(got[i])) end
end
if not went then bad = bad + 1 print("FAIL open: did not navigate") end
assert(bad == 0, bad .. " failures")
print("WEBAPI OK")
