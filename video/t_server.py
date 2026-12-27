import sys,time,urllib.request as r
from PIL import Image,ImageDraw
B='http://127.0.0.1:8791'
def g(p):
    t=time.time()
    try: d=r.urlopen(B+p,timeout=40).read();c=200
    except r.HTTPError as e: d=e.read();c=e.code
    print(p[:60],c,len(d),'%.2fs'%(time.time()-t));return c,d
c,h=g('/search?q=minecraft');print(h[-330:]);assert b'watch?v=' in h
c,d=g('/open?v=aqz-KE-bpKQ&s=79x36,51x17&t=60');sid=d.split()[0].decode();print(d)
for k in range(4): c,d=g(f'/c/{sid}/{k}');assert c==200
n,fps,grp,al,*bl=map(int,d[:d.index(b'\n')].split());print(n,fps,grp,al,bl);o=d.index(b'\n')+1+al
assert n==40 and al==12000 and bl[0]==4*48+40*36*79*3 and len(d)==o+sum(bl)
pal=d[o:o+48];o+=48;im=Image.new('RGB',(79*6,36*9));D=ImageDraw.Draw(im);P=[tuple(pal[i*3:i*3+3]) for i in range(16)]
for y in range(36):
    for x in range(79):
        c=d[o+x]-128;f=P[int(chr(d[o+79+x]),16)];b=P[int(chr(d[o+158+x]),16)]
        for i in range(6): D.rectangle([x*6+i%2*3,y*9+i//2*3,x*6+i%2*3+2,y*9+i//2*3+2],fill=f if i<5 and c>>i&1 else b)
    o+=79*3
im.save('frame.png')
assert g('/open?v=../../etc&s=79x36')[0]==400 and g('/c/000000000000/0')[0]==404 and g(f'/close/{sid}')[0]==200
print('SERVIDOR OK')
