# output of r.lua -> PNG with the game's aspect ratio: letter 6x9, square dot (doubled here, 12x18)
import sys
from PIL import Image,ImageDraw,ImageFont
src,dst,y0,n=sys.argv[1],sys.argv[2],int(sys.argv[3]),int(sys.argv[4])
d=open(src,'rb').read();i=d.index(b'\n');h=d[:i].split();w,H=int(h[0]),int(h[1]);pal=['#'+x.decode() for x in h[2:]];d=d[i+1:]
import subprocess
F=ImageFont.truetype(subprocess.check_output(['fc-match','-f','%{file}','monospace:bold']).decode(),17)
n=min(n,H-y0);im=Image.new('RGB',(w*12,n*18));g=ImageDraw.Draw(im)
for r in range(n):
    o=(y0+r)*w*3
    for x in range(w):
        c=d[o+x];f=pal[int(chr(d[o+w+x]),16)];b=pal[int(chr(d[o+2*w+x]),16)];X,Y=x*12,r*18
        g.rectangle([X,Y,X+11,Y+17],fill=b)
        if 128<=c<160:
            for k in range(5):
                if (c-128)>>k&1: a,q=k%2,k//2;g.rectangle([X+a*6,Y+q*6,X+a*6+5,Y+q*6+5],fill=f)
        elif c==7: g.ellipse([X+3,Y+6,X+8,Y+11],fill=f)
        elif c==31: g.polygon([(X+2,Y+6),(X+9,Y+6),(X+6,Y+12)],fill=f)
        elif c>32: g.text((X+1,Y),bytes([c]).decode('latin1'),font=F,fill=f)
im.save(dst)
