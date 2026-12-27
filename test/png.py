# saida do r.lua -> PNG com proporcao do monitor
import sys
from PIL import Image,ImageDraw,ImageFont
src,dst,y0,n=sys.argv[1],sys.argv[2],int(sys.argv[3]),int(sys.argv[4])
d=open(src,'rb').read();i=d.index(b'\n');h=d[:i].split();w,H=int(h[0]),int(h[1]);pal=['#'+x.decode() for x in h[2:]];d=d[i+1:]
import subprocess
F=ImageFont.truetype(subprocess.check_output(['fc-match','-f','%{file}','monospace:bold']).decode(),14)
n=min(n,H-y0);im=Image.new('RGB',(w*9,n*15));g=ImageDraw.Draw(im)
for r in range(n):
    o=(y0+r)*w*3
    for x in range(w):
        c=d[o+x];f=pal[int(chr(d[o+w+x]),16)];b=pal[int(chr(d[o+2*w+x]),16)];X,Y=x*9,r*15
        g.rectangle([X,Y,X+8,Y+14],fill=b)
        if 128<=c<160:
            for k in range(5):
                if (c-128)>>k&1: a,q=k%2,k//2;g.rectangle([X+a*5,Y+q*5,X+a*5+4,Y+q*5+4],fill=f)
        elif c==7: g.ellipse([X+2,Y+5,X+6,Y+9],fill=f)
        elif c==31: g.polygon([(X+1,Y+5),(X+7,Y+5),(X+4,Y+10)],fill=f)
        elif c>32: g.text((X,Y-1),bytes([c]).decode('latin1'),font=F,fill=f)
im.save(dst)
