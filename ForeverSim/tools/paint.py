#!/usr/bin/env python3
"""Draws a picture of the window from the list tests/addon.lua writes with SHOT=<file>.txt.
Usage: tools/paint.py <file>.txt ...   (writes <file>.png beside each)"""
import sys,colorsys,os,re
from PIL import Image,ImageDraw,ImageFont,ImageChops
from functools import lru_cache
D=os.path.join(os.path.dirname(os.path.abspath(__file__)),"..")+"/";S=2;W,H=1366,768
@lru_cache(None)
def tex(n): return Image.open(D+"Media/"+n+".tga").convert("RGBA")
@lru_cache(None)
def font(b,s): return ImageFont.truetype(D+"Fonts/"+{"2":"Fredoka-SemiBold","1":"HankenGrotesk-SemiBold"}.get(str(b),"HankenGrotesk-Regular")+".ttf",round(s*S))
ART={"Grove","Wordmark","RingFrame","RunButton","Logo","Minimap","Icon"}
@lru_cache(None)
def game(i,grey):
    h=(int(float(i))*0.381966)%1; a=[int(255*x) for x in colorsys.hsv_to_rgb(h,.55 if not grey else 0,.62)]
    im=Image.new("RGBA",(64,64),tuple(a)+(255,)); d=ImageDraw.Draw(im); d.polygon([(12,52),(32,12),(52,52)],fill=tuple(min(255,x+70) for x in a)+(255,)); im.putalpha(tex("Mask").getchannel("A")); return im
@lru_cache(None)
def zam(n):
    # a real game icon by name, for showcase pictures (tests/addon.lua SHOWCASE): fetched once
    import io,urllib.request
    d=os.environ.get("SHOWCASE","/tmp"); f=os.path.join(d,"icon-"+n+".jpg")
    if not os.path.exists(f): open(f,"wb").write(urllib.request.urlopen("https://wow.zamimg.com/images/wow/icons/large/%s.jpg"%n,timeout=20).read())
    return Image.open(f).convert("RGBA")
def paint(src,out,box=None):
    im=Image.new("RGBA",(W*S,H*S),(74,84,70,255))
    for line in open(src):
        if line.startswith("#box"):
            _,bl,bb,br,bt=line.split("\t"); box=(float(bl)-16,H-float(bt)-16,float(br)+16,H-float(bb)+16); continue
        k,l,b,r,t,cr,cg,cb,a,size,bold,just,coord,clip,grey,nw,eb,data=line.rstrip("\n").split("\t")
        l,b,r,t,a,size=map(float,(l,b,r,t,a,size)); col=tuple(int(max(0,min(1,float(x)))*255) for x in(cr,cg,cb))
        if a<=0: continue
        lay=None
        if k in("solid","tex"):
            x0,y0,x1,y1=round(l*S),round((H-t)*S),round(r*S),round((H-b)*S); w,h=x1-x0,y1-y0
            if w<=0 or h<=0: continue
            if k=="solid": p=Image.new("RGBA",(w,h),col+(255,))
            else:
                n=data.split("\\")[-1]
                if data.startswith("zam:") or (os.environ.get("SHOWCASE") and "Interface\\Icons\\" in data):
                    q=zam(data[4:] if data.startswith("zam:") else n.lower()); c=list(map(float,coord.split(","))); p=q.resize((w,h),Image.LANCZOS,box=(c[0]*q.width,c[2]*q.height,c[1]*q.width,c[3]*q.height))
                    if grey=="1": p=p.convert("LA").convert("RGBA")
                elif "ForeverSim" not in data:
                    p=game(str(sum(map(ord,n))),grey=="1").resize((w,h),Image.LANCZOS)
                    if col!=(255,255,255): p=Image.merge("RGBA",[c.point(lambda v,m=m:v*m//255) for c,m in zip(p.split()[:3],col)]+[p.getchannel("A")])
                else:
                    q=tex(n); c=list(map(float,coord.split(","))); p=q.resize((w,h),Image.LANCZOS,box=(c[0]*q.width,c[2]*q.height,c[1]*q.width,c[3]*q.height))
                    if n not in ART: p=Image.merge("RGBA",[Image.new("L",(w,h),v) for v in col]+[p.getchannel("A")])
            if a<1: p.putalpha(p.getchannel("A").point(lambda v:int(v*a)))
            im.alpha_composite(p,(max(0,x0),max(0,y0)))
        else:
            data=re.sub(r"\|c[0-9a-fA-F]{8}|\|r","",data)
            f=font(bold,size); lines=data.split("\\n"); lh=size*1.2+(4 if len(lines)>1 else 0)
            lay=Image.new("RGBA",im.size,(0,0,0,0)) if clip else im
            tmp=Image.new("RGBA",(int(max(1,(r-l)+400)*S),int((lh*len(lines)+10)*S)),col+(0,)); d=ImageDraw.Draw(tmp)
            y=H-t if eb=="0" else H-(t+b)/2-size*.6
            if eb=="1": l+=8
            for i,s in enumerate(lines):
                if float(nw): 
                    q=s
                    while f.getlength(q+("..." if q!=s else ""))>float(nw)*S+1: q=q[:-1]
                    s=q+("..." if q!=s else "")
                wd=f.getlength(s)/S; x=0 if just=="LEFT" else (r-l-wd)/2 if just=="CENTER" else r-l-wd
                d.text((x*S+200*0,i*lh*S+size*.1*S),s,font=f,fill=col+(int(255*a),))
            pos=(round(l*S),round(y*S))
            if clip:
                lay.alpha_composite(tmp,(max(0,pos[0]),max(0,pos[1]))) if pos[1]>=0 else None
                x,y0,z,w=map(float,clip.split(",")); m=Image.new("L",im.size,0); m.paste(255,(round(x*S),round((H-w)*S),round(z*S),round((H-y0)*S))); lay.putalpha(ImageChops.multiply(lay.getchannel("A"),m)); im.alpha_composite(lay)
            else: im.alpha_composite(tmp,(max(0,pos[0]),max(0,pos[1])))
    if box: im=im.crop([v*S for v in box])
    im.convert("RGB").save(out)
for a in sys.argv[1:]:
    paint(a,a[:-4]+".png")
