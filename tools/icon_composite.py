# Launcher icon: composites /tmp/ssz_stills/icon_a (hero in the arena) over icon_b (arena only, _hide=1) from tools/icon_render.gd.
# Writes icon.png (1024), icon_192.png, icon_adaptive_fg.png / icon_adaptive_bg.png (432). Run from the repo root.
from PIL import Image, ImageChops, ImageFilter
import numpy as np
S='/tmp/ssz_stills/'
a=Image.open(S+'icon_a/vrm_icon.png').convert('RGB')
mask=Image.new('L',(1024,1024))
from PIL import ImageDraw
# fill holes: flood the outside, everything not reached is subject
import numpy as _np
_a=_np.array(Image.open(S+'icon_a/vrm_icon.png').convert('RGB')).astype(int)
_b=_np.array(Image.open(S+'icon_b/vrm_icon.png').convert('RGB')).astype(int)
_d=(_np.abs(_a-_b).sum(axis=2)>4).astype(_np.uint8)*255
m0=Image.fromarray(_d).filter(ImageFilter.MaxFilter(31)).filter(ImageFilter.MinFilter(31))
filled=m0
# bust: drop the guard fists (left edge, lower half) and fade the body out toward the bottom
arr=np.array(filled).astype(float)
yy_,xx_=np.mgrid[0:1024,0:1024]
arr[(xx_<250)&(yy_>520)]=0
fade=np.clip((860-yy_)/200.0,0,1)
arr*=fade
mask=Image.fromarray(arr.astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2))
W=1024
# dark background: vertical gradient, faint violet
yy=np.linspace(0,1,W)[:,None]*np.ones((1,W))
bg=np.stack([14+10*(1-yy),10+6*(1-yy),22+14*(1-yy)],axis=2).astype(np.uint8)
bgI=Image.fromarray(bg)
ACC=(242,31,46)
def build(subject, mask, size):
    # accent rim: a crescent on the right (shadow) side + soft glow
    m=np.array(mask).astype(float)/255
    sh=np.roll(m,-16,axis=1)      # shifted left
    crescent=np.clip(m-sh,0,1)
    cres=Image.fromarray((crescent*255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(2))
    glow=Image.fromarray((m*255).astype(np.uint8)).filter(ImageFilter.MaxFilter(15)).filter(ImageFilter.GaussianBlur(14))
    out=bgI.copy()
    out=Image.composite(Image.new('RGB',(W,W),(int(ACC[0]*.35),int(ACC[1]*.35),int(ACC[2]*.35))),out,glow.point(lambda v:int(v*0.55)))
    out.paste(subject,(0,0),mask)
    out=Image.composite(Image.new('RGB',(W,W),ACC),out,cres.point(lambda v:min(255,int(v*1.4))))
    return out
icon=build(a,mask,W)
# vignette
v=np.array(icon).astype(float)
r=np.hypot(*(np.mgrid[0:W,0:W]-W/2))/ (W*0.72)
v*= (1-0.35*np.clip(r,0,1)**2)[:,:,None]
icon=Image.fromarray(v.clip(0,255).astype(np.uint8))
icon.save('icon.png')
# adaptive: background layer plain gradient, foreground subject with transparency inside the safe zone
fg=Image.new('RGBA',(W,W),(0,0,0,0))
sub=icon.copy().convert('RGBA')
# foreground = subject + rim only (alpha from mask dilated)
al=mask.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(1))
fg_sub=Image.new('RGBA',(W,W),(0,0,0,0)); fg_sub.paste(icon.convert('RGBA'),(0,0),al)
bbox=al.point(lambda v:255 if v>20 else 0).getbbox()
crop=fg_sub.crop(bbox)
target=300  # safe zone ~264-288 px of 432
sc=target/max(crop.size)
crop=crop.resize((int(crop.size[0]*sc),int(crop.size[1]*sc)),Image.LANCZOS)
F=Image.new('RGBA',(432,432),(0,0,0,0)); F.paste(crop,((432-crop.size[0])//2,(432-crop.size[1])//2+6),crop)
F.save('icon_adaptive_fg.png')
B=bgI.resize((432,432),Image.LANCZOS)
B.save('icon_adaptive_bg.png')
icon.resize((192,192),Image.LANCZOS).save('icon_192.png')
# preview: round mask test
prev=Image.new('RGB',(432,432)); prev.paste(B,(0,0)); prev.paste(F,(0,0),F)
circ=Image.new('L',(432,432),0)
from PIL import ImageDraw
ImageDraw.Draw(circ).ellipse((0,0,431,431),fill=255)
pv=Image.new('RGB',(432,432),(40,40,40)); pv.paste(prev,(0,0),circ)
sheet=Image.new('RGB',(1024+432+20,1024),(30,30,30)); sheet.paste(icon,(0,0)); sheet.paste(pv,(1044,0)); sheet.save('/tmp/icon_sheet.png')
