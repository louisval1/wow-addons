import sys
from PIL import Image, ImageDraw, ImageFont
M=sys.argv[1]; S=2
img=Image.open(M+"/lobby/bg.blp").convert("RGBA").resize((880*S,640*S))
d=ImageDraw.Draw(img)
F="/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
def t(s,x,y,sz,anchor="mm",col=(255,237,204)):
    d.text((x*S,y*S),s,font=ImageFont.truetype(F,sz*S),fill=col,anchor=anchor,stroke_width=S,stroke_fill=(0,0,0))
def paste(p,x,y,w,h,crop=None):
    im=Image.open(M+"/"+p).convert("RGBA")
    if crop: im=im.crop(crop)
    im=im.resize((int(w*S),int(h*S))); img.alpha_composite(im,(int((x-w/2)*S),int((y-h/2)*S)))
d.text((444*S,33*S),"Blackjack",font=ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf",34*S),fill=(255,204,82),anchor="mm",stroke_width=S,stroke_fill=(40,25,0))
t("Host a table",197,104,20,col=(255,209,89))
ICON={"chips":("icons",1),"small":("icons",2),"big":("icons",3),"chair":("icons",4),"timer":("icons",5),"cards":("icons",6),"refresh":("icons",7),"leave":("uiicons",4),"rebuy":("uiicons",6),"guild":("uiicons",7),"party":("uiicons",8)}
def icon(name,x,y,sz):
    f,i=ICON[name]; i-=1; im=Image.open(M+"/lobby/"+f+".blp").convert("RGBA"); W,H=im.size
    c,r=i%4,i//4; paste("lobby/"+f+".blp",x,y,sz,sz,crop=(c*W//4,r*H//2,(c+1)*W//4,(r+1)*H//2))
def plaque(label,x,y,w,h,size,ic=None):
    paste("lobby/button.blp",x,y,w,h)
    if ic:
        inset=max(h*0.42,w*0.1+2); icon(ic,x-w/2+inset+h*0.31,y,h*0.62)
        sw=d.textlength(label,font=ImageFont.truetype(F,size*S))/S; right=inset+h*0.62+4; off=0
        if (w-sw)/2<right: off=(right+(w-inset))/2-w/2
        t(label,x+off,y,size)
    else: t(label,x,y,size)
icons=["chips","small","big","chair","timer","rebuy","cards","leave"]
labels=[("Starting chips","1000"),("Minimum bet","10"),("Maximum bet","500"),("Seats (1-6)","6"),("Turn timer (sec)","30"),("Rebuys per player","Unlimited"),("Dealer on soft 17","Stands"),("Surrender","Allowed")]
for i,(l,v) in enumerate(labels):
    y=140+i*34
    icon(icons[i],64,y,30)
    t(l,94,y,13,anchor="lm")
    if i>=5: paste("lobby/button.blp",280,y,104,30); t(v,280,y,11,col=(255,219,115))
    else: paste("lobby/input.blp",282,y,88,28); t(v,282,y,13)
    if i<7: paste("lobby/divider.blp",186,y+17,276,17)
plaque("Party / Raid",118,420,132,38,12)
plaque("Guild",256,420,132,38,12)
plaque("Open table",186,482,262,66,18,"cards")
t("Open tables",538,107,20,col=(255,209,89))
plaque("Refresh",782,107,128,44,13,"refresh")
t("No tables found yet.",606,270,14); t("Ask a friend in your group or guild to open one,",606,300,12); t("or open your own.",606,318,12)
t("Everyone needs the Blackjack addon and must be in your party, raid or guild.",440,570,11)
t("You all play against the house. Chips are pretend: no gold ever changes hands.",440,588,11)
img.convert("RGB").save(sys.argv[2],quality=88)
