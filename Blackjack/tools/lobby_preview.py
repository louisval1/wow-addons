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
labels=[("Starting chips","1000"),("Minimum bet","10"),("Maximum bet","500"),("Seats (1-6)","6"),("Turn timer (sec)","30"),("Rebuys per player","Unlimited"),("Dealer on soft 17","Stands"),("Surrender","Allowed")]
for i,(l,v) in enumerate(labels):
    y=140+i*34
    paste("lobby/icons.blp",64,y,30,30,crop=(0,0,256,256))
    t(l,94,y,13,anchor="lm")
    if i>=5: paste("lobby/button.blp",280,y,104,30); t(v,280,y,11,col=(255,219,115))
    else: paste("lobby/input.blp",282,y,88,28); t(v,282,y,13)
    if i<7: paste("lobby/divider.blp",186,y+17,276,17)
paste("lobby/button.blp",118,420,132,38); t("Party / Raid",130,420,12)
paste("lobby/button.blp",256,420,132,38); t("Guild",266,420,12)
paste("lobby/button.blp",186,482,262,66); t("Open table",200,482,18)
t("Open tables",538,107,20,col=(255,209,89))
t("Everyone needs the Blackjack addon and must be in your party, raid or guild.",440,570,11)
t("You all play against the house. Chips are pretend: no gold ever changes hands.",440,588,11)
img.convert("RGB").save(sys.argv[2],quality=88)
