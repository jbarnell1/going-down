"""The Annex's picture, 2 of 2: the render painted over with brush strokes, big to small, each laid along the edge it
covers, under an old varnish, in a turned walnut frame with a dull gilt slip.

  python paint.py <render.png> <out.webp>          (the game's: godot/assets/props/annex/painting.webp, 512 x 352)
"""
import numpy as np, sys
from PIL import Image, ImageFilter
rng=np.random.default_rng(7)
src=Image.open(sys.argv[1]).convert('RGB'); W,H=src.size
a=np.asarray(src.filter(ImageFilter.GaussianBlur(2)),float)
lum=np.asarray(src.convert('L').filter(ImageFilter.GaussianBlur(5)),float); gy,gx=np.gradient(lum); mag=np.hypot(gx,gy)
from PIL import ImageDraw
out=Image.new('RGB',(W,H),(150,122,70)); d=ImageDraw.Draw(out,'RGBA')
# strokes, big to small, along the edges of what they paint
for size,n,al in ((34,2600,235),(18,7000,225),(9,16000,215),(5,30000,215),(3,26000,225)):
    xs=rng.integers(0,W,n); ys=rng.integers(0,H,n)
    for x,y in zip(xs,ys):
        if size<=9 and mag[y,x]<{9:1.0,5:1.5,3:2.4}[size]: continue
        ang=np.arctan2(gx[y,x],-gy[y,x]) if mag[y,x]>.35 else rng.normal(1.2,.25)
        ang+=rng.normal(0,.12); L=size*rng.uniform(1.2,2.4 if size>9 else 1.8); c=a[y,x]*rng.uniform(.93,1.07)+rng.normal(0,4,3); c=tuple(int(v) for v in np.clip(c,0,255))
        dx,dy=np.cos(ang)*L/2,np.sin(ang)*L/2; d.line((x-dx,y-dy,x+dx,y+dy),fill=c+(al,),width=max(2,int(size*.55)))
b=np.asarray(out,float)
# the weave and an old varnish: warmer, darker to the edges
yy,xx=np.mgrid[0:H,0:W]; b*= (1+.03*np.sin(xx*1.9)*np.sin(yy*1.9))[...,None]
r=np.hypot((xx/W-.5)*1.1,(yy/H-.5)*1.1); b*=np.clip(1.10-.55*r**2,0,1.1)[...,None]; b*=np.array([1.04,1.0,.90])
# The frame: 26 pixels, lit from above.
fw,fh,f=512,352,26
pic=Image.fromarray(np.clip(b*1.06,0,255).astype('uint8')).resize((fw-2*f,fh-2*f),Image.LANCZOS)
fr=np.zeros((fh,fw,3)); yy,xx=np.mgrid[0:fh,0:fw]; dist=np.minimum.reduce([xx,yy,fw-1-xx,fh-1-yy]).astype(float)
top=(dist==yy); bot=(dist==fh-1-yy); lit=np.where(top,1.18,np.where(bot,.74,.95))
round_=.72+.5*np.sin(np.clip(dist/19,0,1)*np.pi)
along=np.where(top|bot,xx,yy); grain=1+.07*np.sin(along*.21+dist*1.3+2*np.sin(along*.031))+rng.normal(0,.02,(fh,fw))
fr[:]=np.array([122,84,50]); fr*=(lit*round_*grain)[...,None]
gilt=(dist>=19)&(dist<24); fr[gilt]=(np.array([190,158,92])*(np.where(top,.85,np.where(bot,1.1,1.0))*grain)[...,None])[gilt]
fr[dist>=24]=(46,34,22); fr[dist<1]=(58,40,26)
img=Image.fromarray(np.clip(fr,0,255).astype('uint8')); img.paste(pic,(f,f)); img.save(sys.argv[2],quality=90,method=6)
