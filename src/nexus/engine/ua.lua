-- estilo padrao do navegador
return [[
*{border:0 solid currentcolor}
html,body,address,article,aside,blockquote,center,details,dialog,dd,div,dl,dt,fieldset,figcaption,figure,footer,form,h1,h2,h3,h4,h5,h6,header,hgroup,hr,main,menu,nav,ol,p,pre,search,section,summary,ul,optgroup{display:block}
head,script,style,template,noscript,datalist,param,area,title,dialog,source,track,rp,audio,object,embed{display:none}
[hidden],input[type=hidden],[popover],dialog:not([open]){display:none}
slot{display:contents}
html{color:#000}
body{margin:8px}
p,blockquote,figure,dl,ul,ol,menu,pre{margin:16px 0}
blockquote,figure{margin-left:24px;margin-right:24px}
dd{margin-left:24px}
ul,ol,menu{padding-left:24px;list-style-type:disc}
ol{list-style-type:decimal}
ul ul,ol ul,ul ol,ol ol{margin-top:0;margin-bottom:0}
li{display:list-item}
h1{font-size:2em;margin:16px 0}h2{font-size:1.5em;margin:16px 0}h3,h4,h5,h6{margin:16px 0}
a[href]{color:#0000ee;text-decoration:underline}
pre,textarea{white-space:pre-wrap}
nobr{white-space:nowrap}
center{text-align:-webkit-center}
hr{border-top:1px solid #808080;margin:8px 0}
table{display:table;border-spacing:0;text-align:left}
tr{display:table-row}td,th{display:table-cell;padding:1px}
thead,tbody,tfoot{display:table-row-group}
caption{display:block;text-align:center}
th{text-align:center}
img,svg,video,canvas,iframe{display:inline-block}
button,input,select,textarea{display:inline-block;color:#000;text-align:center;box-sizing:border-box}
input,textarea,select{text-align:left;background-color:#fff;border:1px solid #808080}
button,input[type=submit],input[type=button]{background-color:#ddd;padding:0 8px}
option{display:none}
mark{background-color:#ff0;color:#000}
fieldset{border:1px solid #808080;padding:8px}
summary{display:list-item;list-style-type:none}
]]
