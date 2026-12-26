import math,os
SP=[("Auto Shot",47.5,0),("Aimed Shot",22.2,1),("Serpent Sting",10.4,3),("Sniper Shot",9.5,2),("Summon Hawk",7.3,5),("Arcane Shot",3.1,4)]
ST=[("Crit","+9.69","1%","41"),("Weapon damage","+2.66","1 DPS","11"),("Hit","+2.21","1%","9"),("Agility","+0.73","point","3.1"),("Attack power","+0.24","point","1"),("Strength","+0.00","point","0")]
SL=[("Head","Cryptstalker Headpiece",6,0),("Neck","Prestor's Talisman",7,0),("Shoulders","Dragonstalker's Spaulders",8,0),("Back","Cloak of the Fallen God",9,0),("Chest","Dragonstalker's Breastplate",10,0),("Wrists","Dragonstalker's Bracers",11,0),("Hands","Dragonstalker's Gauntlets",12,0),("Ring 1","Band of Accuria",13,0),("Trinket 1","Eye of Diminution",7,1),("Ranged","Larvae of the Great Worm",14,1)]
IT=[("Rhok'delar",75,"+31"),("Ashjre'thul",77,"+28"),("Heartstriker",75,"+24"),("Larvae of the Great Worm",81,"+22"),("Striker's Mark",69,"+14"),("Blastershot Launcher",70,"+9"),("Hurricane",58,"-6"),("Bow of Taut Sinew",56,"-11")]
GR=[("Raid buffs","11 on"),("Consumables","6 on"),("Boss debuffs","5 on")]
CLS="#aad372"
def ic(n,s=22,r=4,extra=""):
    x,y=n%4,n//4
    return f'<i class="ic" style="width:{s}px;height:{s}px;border-radius:{r}px;background-size:{s*4}px;background-position:-{x*s}px -{y*s}px;{extra}"></i>'
FONT="".join(f"@font-face{{font-family:'{f}';src:url('fonts/{p}');font-weight:{w}}}" for f,p,w in [
("Alegreya Sans","AlegreyaSans-Regular.ttf",400),("Alegreya Sans","AlegreyaSans-Medium.ttf",500),("Alegreya Sans","AlegreyaSans-Bold.ttf",700),("Alegreya Sans","AlegreyaSans-ExtraBold.ttf",800),
("Londrina","LondrinaSolid-Regular.ttf",400),("Londrina","LondrinaSolid-Black.ttf",900),("Forum","Forum-Regular.ttf",400),("Hanken","HankenGrotesk%255Bwght%255D.ttf","100 900"),
("Barlow","Barlow-Regular.ttf",400),("Barlow","Barlow-Medium.ttf",500),("Barlow","Barlow-SemiBold.ttf",600),
("BarlowC","BarlowCondensed-Medium.ttf",500),("BarlowC","BarlowCondensed-SemiBold.ttf",600),("BarlowC","BarlowCondensed-Bold.ttf",700)])
FONT+="@font-face{font-family:Quattro;src:url(fonts/Quattrocento-Bold.ttf);font-weight:100 900}@font-face{font-family:Eczar;src:url(fonts/Eczar.ttf);font-weight:400 800}@font-face{font-family:Fredoka;src:url(fonts/Fredoka.ttf);font-weight:300 700}"
BASE=FONT+"""*{box-sizing:border-box;margin:0}body{width:1280px;background:radial-gradient(circle at 50% 30%,#59644f,#363e33);font-size:14px;line-height:1.25}
.ic{display:inline-block;background-image:url(art/shared/icons.png);flex:none}.row{display:flex;align-items:center}.g{flex:1}
.x{position:absolute;width:28px;height:28px;display:grid;place-items:center;font:400 20px Hanken}
.abs{position:absolute}.bg{background-size:100% 100%}b{font-weight:700}
"""
def page(name,css,body,h): open(name+".html","w").write(f"<!doctype html><meta charset=utf8><style>{BASE}body{{height:{h}px;position:relative;overflow:hidden}}{css}</style>{body}")
def gear(slotrow,itemrow): return "".join(slotrow(*s,i) for i,s in enumerate(SL)),"".join(itemrow(*t,i) for i,t in enumerate(IT))

# ---------------- A: training yard
css="""body{font-family:'Alegreya Sans';color:#efe6d2;font-size:15px}
.w{left:24px;top:24px;width:808px;height:632px;border-radius:10px;overflow:hidden;box-shadow:0 10px 30px #0008;background:#18222e}
.scene{left:0;top:0;width:290px;height:632px;background:#2b3a4a url(art/a/yard.png) center/cover}
.scene:after{content:'';position:absolute;inset:0;background:linear-gradient(#18222ee6 0,#18222e99 28%,transparent 45%,transparent 74%,#18222ecc)}
.dum{left:5px;top:150px;width:280px;height:420px;background:url(art/a/dummy.png) center/contain no-repeat}
.num{font:900 84px/0.9 Londrina;color:#efe6d2;letter-spacing:.5px}
h2{font:900 23px/1 Londrina;letter-spacing:.3px;color:#e3be62}
.p{left:290px;top:0;width:518px;height:632px;background:linear-gradient(#1c2b3a99,#1c2b3a99),url(art/a/panel.png) center/112% 106%}
.sub{color:#b9c2c6}.bar{height:14px;background:#101821;border-radius:3px;flex:1;overflow:hidden}.bar u{display:block;height:100%;background:#aad372;border-radius:3px}
.btn{background:url(art/a/button.png) center/100% 100%;display:grid;place-items:center;font:900 25px Londrina;color:#fff6e4;z-index:3}
.tg{background:#101821cc;border-radius:6px;padding:8px 10px;width:148px}.ck{width:17px;height:17px;border-radius:4px;background:#e3be62;color:#18222e;display:grid;place-items:center;font:900 13px Hanken}
.lk{color:#e3be62;font-weight:700}
.tab{font:900 19px Londrina;color:#efe6d2;padding:7px 15px;border-radius:6px;background:#101821cc}.tab.on{background:#e3be62;color:#18222e}
.d{left:818px;top:44px;width:438px;height:592px;border-radius:0 10px 10px 0;overflow:hidden;box-shadow:0 10px 30px #0008;background:linear-gradient(#1c2b3a99,#1c2b3a99),url(art/a/panel.png) center/125% 106%}
.sl{height:44px;padding:0 9px;gap:9px;border-radius:6px}.sl.on{background:#e3be62;color:#18222e}
"""
s,i=gear(lambda a,b,c,p,n:f'<div class="row sl {"on" if a=="Ranged" else ""}">{ic(c,32,5)}<div><div style="font-size:12.5px;opacity:.75;line-height:1.05">{a}</div><div style="width:138px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;font-weight:{700 if p else 500};color:{"inherit" if a=="Ranged" else CLS if p else "inherit"}">{b}</div></div></div>',
lambda a,l,v,n:f'<div class="row" style="height:41px;gap:8px;{"background:#101821cc;border-radius:6px;" if n==3 else ""}padding:0 8px">{ic(14,28,5)}<span class="g" style="line-height:1.05;font-weight:500">{a}</span><b style="color:{"#ef8b78" if v[0]=="-" else CLS}">{v}</b></div>')
body=f"""<div class="abs d"><div class="abs" style="left:26px;top:20px"><h2 style="font-size:28px;color:#efe6d2">Gear</h2><div class=sub>Try other items before you farm them</div></div><div class=x style="right:14px;top:14px">×</div>
<div class=abs style="left:22px;top:78px;width:200px">{s}</div>
<div class=abs style="left:228px;top:82px;width:194px"><h2 style="padding:0 8px 6px">Ranged</h2>{i}<div class=sub style="padding:8px 8px 0;line-height:1.15">Your 2 picks together:<br><b style="color:{CLS}">+26 DPS</b></div></div>
<div class="abs btn" style="left:228px;bottom:18px;width:190px;height:52px;font-size:21px">Simulate 2 picks</div></div>
<div class="abs w"><div class="abs scene"></div><div class="abs dum"></div>
<div class=abs style="left:22px;top:20px;z-index:3"><div class=num>930</div><div style="font:900 24px/1 Londrina;color:{CLS}">damage per second</div><div class=sub style="margin-top:4px">Give or take 11, from 400 fights</div></div>
<div class="abs btn" style="left:35px;bottom:18px;width:220px;height:62px;font-size:30px">Run</div>
<div class="abs p"><div class=abs style="left:28px;top:20px;right:50px"><div class=row style="gap:12px"><div class=g><div style="font:900 30px/1 Londrina;color:{CLS}">Marksmanship <span style="color:#efe6d2">Hunter</span></div></div></div></div><div class="abs bg" style="right:48px;top:-6px;width:150px;height:75px;background-image:url(art/a/wordmark.png)"></div><div class=x style="right:12px;top:14px">×</div>
<div class="abs row" style="left:28px;top:64px;gap:8px"><span class="tab on">Gear</span><span class=tab>History</span><span class=tab>Rank builds</span><span class=sub style="margin-left:14px">Fight length <b class=lk>2 minutes</b></span></div>
<div class="abs row" style="left:28px;top:118px;gap:9px">{"".join(f'<div class=tg><div class=row style="gap:7px"><span class=ck>✓</span><b>{a}</b></div><div class=row style="margin-top:5px"><span class="sub g">{n}</span><span class=lk>Choose</span></div></div>' for a,n in GR)}</div>
<div class=abs style="left:28px;top:200px;width:462px"><h2 style="margin-bottom:8px">Damage by spell</h2>{"".join(f'<div class=row style="height:32px;gap:10px">{ic(k,26,5)}<span style="width:118px;font-weight:500;font-size:16px">{a}</span><span class=bar><u style="width:{v/.475}%"></u></span><b style="width:52px;text-align:right;font-size:16px">{v}%</b></div>' for a,v,k in SP)}</div>
<div class=abs style="left:28px;top:434px;width:462px"><h2 style="margin-bottom:6px">What each stat is worth</h2>{"".join(f'<div class=row style="height:24px"><span style="width:154px;font-weight:500;font-size:16px">{a}</span><span class=g><b style="color:{CLS if v!="+0.00" else "#b9c2c6"}">{v} DPS</b> <span class=sub>per {u}</span></span><span class=sub>{r} attack power</span></div>' for a,v,u,r in ST)}</div>
</div></div>"""
page("a-window",css,body,680)

# ---------------- B: hourglass
def arc(cx,cy,r,a0,a1): 
    p=lambda a:(cx+r*math.sin(a),cy-r*math.cos(a)); (x0,y0),(x1,y1)=p(a0),p(a1)
    return f"M{x0:.1f},{y0:.1f}A{r},{r} 0 {int(a1-a0>math.pi)} 1 {x1:.1f},{y1:.1f}"
cols=["#aad372","#7fbf8a","#f0ddaa","#d2a262","#5aa9a0","#f07f5a"]
t=0;segs=""
for (n,v,k),c in zip(SP,cols):
    a0,a1=t*2*math.pi/100+.025,(t+v)*2*math.pi/100-.025; t+=v
    segs+=f'<path d="{arc(180,180,136,a0,a1)}" stroke="{c}" stroke-width="17" fill="none"/>'
css="""body{font-family:Hanken;color:#e9eee6;font-size:13px}
.w{left:24px;top:24px;width:808px;height:632px;border-radius:16px;overflow:hidden;box-shadow:0 10px 30px #0008,inset 0 0 0 1px #b0804588;background:linear-gradient(#0e2f3399,#0e2f3399),url(art/b/panel.png) center/cover #0e2f33}
.d{left:816px;top:46px;width:440px;height:588px;border-radius:0 16px 16px 0;overflow:hidden;box-shadow:0 10px 30px #0008,inset 0 0 0 1px #b0804566;background:#0b2629}
h2{font:400 21px/1.1 Forum;color:#f0ddaa}.sub{color:#9dbab4}
.ln{height:1px;background:#b0804555}.lk{color:#f0ddaa;font-weight:600}
.btn{background:url(art/b/button.png) center/108% 170%;display:grid;place-items:center;font:700 16px Hanken;color:#0e2f33}
.dot{width:10px;height:10px;border-radius:5px;background:#f0ddaa;box-shadow:0 0 0 3px #0e2f33,0 0 0 4px #b08045}
.sl{height:44px;gap:10px;padding:0 10px;border-radius:22px}.sl.on{background:#174a4c}
"""
s,i=gear(lambda a,b,c,p,n:f'<div class="row sl {"on" if a=="Ranged" else ""}">{ic(c,30,15)}<div><div class=sub style="font-size:11px;line-height:1.1">{a}</div><div style="width:132px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;font-weight:{600 if p else 450};color:{CLS if p else "inherit"}">{b}</div></div></div>',
lambda a,l,v,n:f'<div class="row" style="height:41px;gap:9px;padding:0 10px;border-radius:21px;{"background:#174a4c;" if n==3 else ""}">{ic(14,26,13)}<span class="g" style="line-height:1.1;font-size:12.5px">{a}</span><b style="color:{"#f07f5a" if v[0]=="-" else CLS}">{v}</b></div>')
body=f"""<div class="abs d"><div class=abs style="left:32px;top:22px"><h2 style="font-size:27px">Gear</h2><div class=sub>Try other items before you farm them</div></div><div class="x sub" style="right:16px;top:14px">×</div>
<div class=abs style="left:22px;top:80px;width:196px">{s}</div><div class=abs style="left:224px;top:90px;bottom:26px;width:1px;background:#b0804544"></div>
<div class=abs style="left:232px;top:86px;width:192px"><h2 style="padding:0 10px 8px">Ranged</h2>{i}<div class=sub style="padding:9px 10px 0">Your 2 picks together:<br><b style="color:{CLS}">+26 DPS</b>, give or take 9</div></div>
<div class="abs btn" style="left:236px;bottom:20px;width:184px;height:42px;font-size:14px">Simulate 2 picks</div></div>
<div class="abs w"><div class="abs bg" style="left:24px;top:14px;width:62px;height:62px;background-image:url(art/b/emblem.png)"></div>
<div class=abs style="left:98px;top:22px"><h2 style="font-size:28px">Marksmanship</h2><div style="color:{CLS};font-weight:600">Hunter</div></div>
<div class="abs row" style="right:58px;top:32px;gap:24px;font:400 20px Forum"><span style="color:#f0ddaa;border-bottom:2px solid #b08045;padding-bottom:3px">Gear</span><span style="padding-bottom:5px">History</span><span style="padding-bottom:5px">Rank builds</span></div><div class="x sub" style="right:16px;top:28px">×</div>
<svg class=abs style="left:22px;top:82px" width=360 height=360><circle cx=180 cy=180 r=136 stroke="#0a2427" stroke-width=21 fill=none />{segs}</svg>
<div class="abs bg" style="left:22px;top:82px;width:360px;height:360px;background-image:url(art/b/ring.png)"></div>
<div class="abs bg" style="left:92px;top:300px;width:220px;height:62px;opacity:.9;background-image:url(art/b/sand.png)"></div>
<div class=abs style="left:22px;top:196px;width:360px;text-align:center"><div style="font:400 92px/.9 Forum;color:#fff7e2">930</div><div style="font-weight:600;color:#f0ddaa;font-size:15px;margin-top:2px">damage per second</div></div>
<div class="abs sub" style="left:22px;top:362px;width:360px;text-align:center;font-size:12px">give or take 11</div>
<div class=abs style="left:416px;top:104px;width:364px"><h2 style="margin-bottom:6px">Damage by spell</h2>{"".join(f'<div class=row style="height:46px;gap:12px;border-top:1px solid #b0804533"><span style="width:4px;height:26px;border-radius:2px;background:{c}"></span>{ic(k,30,15)}<span class=g style="font-size:15px;font-weight:500">{a}</span><span style="font:400 24px Forum">{v}%</span></div>' for (a,v,k),c in zip(SP,cols))}</div>
<div class="abs ln" style="left:28px;right:28px;top:446px"></div>
<div class=abs style="left:28px;top:458px;right:28px"><h2 style="font-size:18px">What each stat is worth</h2><div class=row style="margin-top:7px;align-items:flex-start">{"".join(f'<div style="flex:1"><div class=sub style="font-size:12px;white-space:nowrap">{a}</div><div style="font:400 25px/1.15 Forum;color:{CLS if v!="+0.00" else "#9dbab4"}">{v}</div><div class=sub style="font-size:11.5px">DPS per {u}</div></div>' for a,v,u,r in ST)}</div></div>
<div class=abs style="left:0;right:0;bottom:0;height:70px;background:#0a2427cc;border-top:1px solid #b0804555"></div>
<div class="abs row" style="left:32px;bottom:15px;height:40px;gap:28px">{"".join(f'<div class=row style="gap:12px"><span class=dot></span><div><div style="font-weight:600;font-size:13.5px">{a}</div><div class=sub style="font-size:11.5px">{n}, <span class=lk>choose</span></div></div></div>' for a,n in GR)}<div><div style="font-weight:600;font-size:13.5px">Fight length</div><div class=lk style="font-size:11.5px">2 minutes</div></div></div>
<div class="abs btn" style="right:26px;bottom:14px;width:176px;height:42px">Run</div></div>"""
page("b-window",css,body,680)

# the game's own icons, looked up by spell or item id
def gi(n,s=22,r=4): return f'<img src="icons/{n}.jpg" style="width:{s}px;height:{s}px;border-radius:{r}px;flex:none;display:block">'
_keep=(ic,SP,SL,IT)
ic=gi
SP=[(a,v,k) for (a,v,_),k in zip(SP,(75,20904,13555,1310786,1293527,14287))]
SL=[("Head","Cryptstalker Headpiece",22438,0),("Neck","Prestor's Talisman",19377,0),("Shoulders","Cryptstalker Spaulders",22439,0),("Back","Cloak of the Fallen God",21710,0),("Chest","Cryptstalker Tunic",22436,0),("Wrists","Cryptstalker Wristguards",22443,0),("Hands","Cryptstalker Handguards",22441,0),("Waist","Cryptstalker Girdle",22442,0),("Legs","Cryptstalker Legguards",22437,0),("Feet","Cryptstalker Boots",22440,0),("Ring 1","Ring of the Cryptstalker",23067,0),("Ring 2","Ring of the Godslayer",21596,0),("Trinket 1","Eye of Diminution",23001,1),("Trinket 2","Slayer's Crest",23041,0),("Main hand","Death's Sting",21126,0),("Off hand","High Warlord's Left Claw",234558,0),("Ranged","Larvae of the Great Worm",23557,1)]
IT=[("Huhuran's Stinger",21616,"+31",78),("Blessed Qiraji Musket",21272,"+28",79),("Rhok'delar",18713,"+24",75),("Larvae of the Great Worm",23557,"+22",81),("High Warlord's Recurve",18835,"+14",78),("Buriza-Do Kyanon",278957,"+9",70),("Crystalstring Hornbow",278666,"-6",70),("Hurricane",2824,"-11",53)]
# ---------------- A2: the yard with B's ring
WM=os.environ.get("WM","art/a/wordmark.png")
css="""body{font-family:'Alegreya Sans';color:#efe6d2;font-size:15px}
.w{left:24px;top:24px;width:808px;height:632px;border-radius:10px;overflow:hidden;box-shadow:0 10px 30px #0008;background:#18222e}
.scene{left:0;top:0;width:290px;height:632px;background:#2b3a4a url(art/a/yard.png) center/cover}
.scene:after{content:'';position:absolute;inset:0;background:linear-gradient(#18222ee6 0,#18222e99 28%,transparent 45%,transparent 74%,#18222ecc)}
.dum{left:5px;top:150px;width:280px;height:420px;background:url(art/a/dummy.png) center/contain no-repeat}
.num{font:900 84px/0.9 Londrina;color:#efe6d2;letter-spacing:.5px}
h2{font:900 23px/1 Londrina;letter-spacing:.3px;color:#e3be62}
.p{left:290px;top:0;width:518px;height:632px;background:linear-gradient(#20303f,#1a2734)}
.sub{color:#b9c2c6}.bar{height:14px;background:#101821;border-radius:3px;flex:1;overflow:hidden}.bar u{display:block;height:100%;background:#aad372;border-radius:3px}
.btn{background:url(art/a/button.png) center/100% 100%;display:grid;place-items:center;font:900 25px Londrina;color:#fff6e4;z-index:3}
.tg{background:#101821cc;border-radius:6px;padding:8px 10px;width:148px}.ck{width:17px;height:17px;border-radius:4px;background:#e3be62;color:#18222e;display:grid;place-items:center;font:900 13px Hanken}
.lk{color:#e3be62;font-weight:700}
.tab{font:900 19px Londrina;color:#efe6d2;padding:7px 15px;border-radius:6px;background:#101821cc}.tab.on{background:#e3be62;color:#18222e}
.d{left:818px;top:36px;width:438px;height:608px;border-radius:0 10px 10px 0;overflow:hidden;box-shadow:0 10px 30px #0008;background:linear-gradient(#20303f,#1a2734)}
.sl{height:44px;padding:0 9px;gap:9px;border-radius:6px}.sl.on{background:#e3be62;color:#18222e}
"""
s="".join(f'<div class="row sl {"on" if n==16 else ""}" style="height:31px;gap:8px;padding:0 7px">{ic(c,25,4)}<div style="line-height:1.05"><div style="font-size:10.5px;opacity:.75">{sl}</div><div style="width:150px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;font-size:12.5px;font-weight:{700 if p else 500};color:{"inherit" if n==16 else CLS if p else "inherit"}">{nm}</div></div></div>' for n,(sl,nm,c,p) in enumerate(SL))
i="".join(f'<div class="row" style="height:33px;gap:7px;{"background:#101821cc;border-radius:6px;" if n==3 else ""}padding:0 7px">{ic(l,24,4)}<span class="g" style="min-width:0;line-height:1.08;font-size:12.5px;font-weight:500">{nm}</span><span class=sub style="font-size:12px">{lv}</span><b style="width:27px;text-align:right;font-size:13px;color:{"#ef8b78" if v[0]=="-" else CLS}">{v}</b></div>' for n,(nm,l,v,lv) in enumerate(IT))
FIELD="background:#101821;border-radius:6px;height:30px;padding:0 10px;gap:8px;border:1px solid #3a4b5c"
GLASS='<svg width=14 height=14 viewBox="0 0 14 14"><circle cx=6 cy=6 r=4.4 fill=none stroke="#b9c2c6" stroke-width=1.8 /><path d="M9.4 9.4L13 13" stroke="#b9c2c6" stroke-width=1.8 stroke-linecap=round /></svg>'
SMALL="display:grid;place-items:center;height:30px;border-radius:6px;background:#101821;font-size:12.5px;font-weight:600"
body=f"""<div class="abs d"><div class="abs" style="left:26px;top:14px;right:50px"><h2 style="font-size:28px;color:#efe6d2">Gear</h2><div class=sub style="font-size:12.5px">Pick a slot, then an item. Or Shift + right-click any item.</div></div><div class=x style="right:14px;top:10px">×</div>
<div class=abs style="left:20px;top:68px;width:200px">{s}</div>
<div class=abs style="left:226px;top:72px;width:200px"><h2 style="padding:0 7px 7px">Ranged</h2><div class="row sub" style="{FIELD}">{GLASS}Find by name</div><div style="height:6px"></div>{i}
<div class="row sub" style="padding:7px 7px 0;font-size:12px"><span class=g>1 to 8 of 133</span></div>
<div class="row sub" style="padding:6px 7px 0;font-size:12.5px"><span class=g>Item level up to</span><span class=row style="background:#101821;border:1px solid #3a4b5c;border-radius:6px;width:48px;height:26px;justify-content:center;color:#efe6d2">85</span></div></div>
<div class=abs style="left:233px;bottom:106px;font-size:13px">Your 2 picks: <b style="color:{CLS}">+26 DPS</b></div>
<div class="abs btn" style="left:226px;bottom:50px;width:200px;height:52px;font-size:21px">Simulate 2 picks</div>
<div class="abs row" style="left:226px;bottom:14px;width:200px;gap:6px"><span class=g style="{SMALL}">Reset to worn</span><span class=g style="{SMALL}">Try the 8 best</span></div></div>
<div class="abs w"><div class="abs scene"></div><svg class=abs style="left:8px;top:150px;z-index:2" width=274 height=274 viewBox="0 0 360 360"><circle cx=180 cy=180 r=160 fill="#141e2ae0" /><circle cx=180 cy=180 r=136 stroke="#0d151e" stroke-width=21 fill=none />{segs}</svg>
<div class="abs bg" style="left:8px;top:150px;width:274px;height:274px;z-index:2;background-image:url(art/b/ring.png)"></div>
<div class=abs style="left:8px;top:228px;width:274px;text-align:center;z-index:3"><div class=num style="font-size:80px">930</div><div style="font:900 18px/1.1 Londrina;color:#e3be62">damage per second</div><div class=sub style="margin-top:5px;font-size:14px">give or take 11</div></div>
<div class=abs style="left:0;top:28px;width:290px;text-align:center;z-index:3"><div class=bg style="width:236px;height:118px;margin:-14px auto 0;background-image:url({WM})"></div></div>
<div class=abs style="left:22px;top:440px;width:246px;padding:9px 13px;border-radius:8px;background:#141e2ae6;z-index:3;font-size:12.5px;line-height:1.35"><b style="color:#e3be62">Your character</b><div>1800 ranged attack power, 27.0% crit, 8.7% hit</div><div class=sub>Your own talents are counted</div></div><div class="abs btn" style="left:35px;bottom:18px;width:220px;height:62px;font-size:30px">Run</div>
<div class="abs p"><div class=abs style="left:28px;top:20px;right:50px"><div class=row style="gap:12px"><div class=g><div style="font:900 30px/1 Londrina;color:{CLS}">Marksmanship <span style="color:#efe6d2">Hunter</span></div></div></div></div><div class=x style="right:12px;top:14px">×</div>
<div class="abs row" style="left:28px;top:64px;gap:8px"><span class="tab on">Gear</span><span class=tab>History</span><span class=tab>Rank builds</span><span class=sub style="margin-left:14px">Fight length <b class=lk>2 minutes</b></span></div>
<div class="abs row" style="left:28px;top:118px;gap:9px">{"".join(f'<div class=tg><div class=row style="gap:7px"><span class=ck>✓</span><b>{a}</b></div><div class=row style="margin-top:5px"><span class="sub g">{n}</span><span class=lk>Choose</span></div></div>' for a,n in GR)}</div>
<div class=abs style="left:28px;top:200px;width:462px"><h2 style="margin-bottom:8px">Damage by spell</h2>{"".join(f'<div class=row style="height:32px;gap:10px">{ic(k,26,5)}<span style="width:118px;font-weight:500;font-size:16px">{a}</span><span class=bar><u style="width:{v/.475}%;background:{c}"></u></span><b style="width:52px;text-align:right;font-size:16px">{v}%</b></div>' for (a,v,k),c in zip(SP,cols))}</div>
<div class=abs style="left:28px;top:434px;width:462px"><h2 style="margin-bottom:6px">What each stat is worth</h2>{"".join(f'<div class=row style="height:24px"><span style="width:154px;font-weight:500;font-size:16px">{a}</span><span class=g><b style="color:{CLS if v!="+0.00" else "#b9c2c6"}">{v} DPS</b> <span class=sub>per {u}</span></span><span class=sub>{r} attack power</span></div>' for a,v,u,r in ST)}</div>
</div></div>"""
page("a2-window",css,body,680)
# the four letterings, each with headings in a matching typeface: wordmark, family, weight, size factor
import re
for n,(fam,wt,k) in enumerate([("Quattro",700,.86),("BarlowC",700,1.02),("Eczar",700,.92),("Fredoka",600,.84)],1):
    t=lambda x:re.sub(r"font:900 ([\d.]+)px(/[\d.]+)? Londrina",lambda m:f"font:{wt} {float(m[1])*k:.1f}px{m[2] or ''} {fam}",x)
    b=t(body).replace("font-size:80px",f"font-size:{80*k:.0f}px").replace("art/a/wordmark.png",f"art/wm/{n}.png").replace("height:52px;font-size:21px","height:48px;font-size:18px")
    page(f"a2-{n}",t(css).replace("'Alegreya Sans';color:#efe6d2;font-size:15px","Hanken;color:#efe6d2;font-size:14px"),b.replace("font-size:16px","font-size:15px"),680)

ic,SP,SL,IT=_keep

# ---------------- C: calculating engine
DW,DH=430,252
def dialnums(cx,cy,r):
    o=""
    for k,g in enumerate([-75,-56.6,-32.7,0,32.7,56.6,75]):
        a=math.radians(g); o+=f'<text x="{cx+r*math.sin(a)+(12 if k==5 else 0)-(12 if k==1 else 0):.0f}" y="{cy-r*math.cos(a)+6:.0f}" text-anchor="middle">{k*200}</text>'
    return o
css="""body{font-family:Barlow;color:#f1e7cf;font-size:14px}
.w{left:24px;top:20px;width:808px;height:660px;border-radius:14px;box-shadow:0 10px 30px #0009;background:url(art/c/front.png) center/100% 100%}
.d{left:812px;top:48px;width:444px;height:604px;border-radius:6px;box-shadow:0 10px 30px #0009;background:url(art/c/drawer.png) center/103% 102%}
h2{font:700 20px/1 BarlowC;color:#d2a24a}.sub{color:#cdb9a4}.lk{color:#e8c37a;font-weight:600}
.win{background:#1b1719;border-radius:8px;box-shadow:inset 0 2px 6px #000,0 1px 0 #ffffff18}
.bar{height:12px;border-radius:6px;background:#0f0c0d;box-shadow:inset 0 1px 3px #000;flex:1;padding:2px}.bar u{display:block;height:8px;border-radius:4px;background:linear-gradient(#cdf09a,#8fba58)}
.btn{background:url(art/c/button.png) center/100% 100%;display:grid;place-items:center;font:700 24px BarlowC;color:#10240f}
.key{font:700 17px BarlowC;padding:7px 14px;border-radius:6px;background:#f1e7cf;color:#3a1218;box-shadow:0 3px 0 #a08e6c}.key.on{background:#d2a24a;transform:translateY(2px);box-shadow:0 1px 0 #7c5c24}
.sl{height:45px;gap:9px;padding:0 8px;border-radius:6px}.sl.on{background:#f1e7cf;color:#3a1218}
svg text{font:600 17px BarlowC;fill:#3a1218}
"""
s,i=gear(lambda a,b,c,p,n:f'<div class="row sl {"on" if a=="Ranged" else ""}">{ic(c,32,4)}<div><div style="font-size:11.5px;opacity:.75;line-height:1.1">{a}</div><div style="width:130px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;font-weight:{600 if p else 500};color:{"inherit" if a=="Ranged" else CLS if p else "inherit"}">{b}</div></div></div>',
lambda a,l,v,n:f'<div class="row" style="height:41px;gap:8px;padding:0 8px;border-radius:6px;{"background:#0f0c0d;" if n==3 else ""}">{ic(14,28,4)}<span class="g" style="line-height:1.1;font-size:13px">{a}</span><b style="font:700 18px BarlowC;color:{"#ef8b78" if v[0]=="-" else CLS}">{v}</b></div>')
need=32.7+.65*23.9
body=f"""<div class="abs d"><div class=abs style="left:44px;top:34px"><h2 style="font-size:26px">Gear</h2><div class=sub style="font-size:13px">Try other items before you farm them</div></div><div class=x style="right:26px;top:28px">×</div>
<div class=abs style="left:32px;top:90px;width:190px">{s}</div>
<div class=abs style="left:226px;top:94px;width:188px"><h2 style="padding:0 8px 8px">Ranged</h2>{i}<div class=sub style="padding:8px 8px 0;line-height:1.2">Your 2 picks together:<br><b style="color:{CLS}">+26 DPS</b></div></div>
<div class="abs btn" style="left:228px;bottom:28px;width:184px;height:46px;font-size:18px">Simulate 2 picks</div></div>
<div class="abs w"><div class=abs style="left:44px;top:36px"><div style="font:700 30px/1 BarlowC;color:#f1e7cf">Marksmanship</div><div style="font:600 19px BarlowC;color:{CLS}">Hunter</div></div>
<div class="abs row" style="right:80px;top:40px;gap:9px"><span class="key on">Gear</span><span class=key>History</span><span class=key>Rank builds</span></div><div class="abs bg" style="left:240px;top:12px;width:188px;height:94px;background-image:url(art/c/wordmark.png)"></div><div class=x style="right:38px;top:42px">×</div>
<div class="abs bg" style="left:36px;top:100px;width:{DW}px;height:{DH}px;background-image:url(art/c/dial.png)"></div>
<svg class=abs style="left:36px;top:100px" width={DW} height={DH}>{dialnums(DW/2,DH*.86,DW*.262)}</svg>
<div class=abs style="left:{36+DW/2-22}px;top:{100+DH*.856-154}px;width:44px;height:176px;background:url(art/c/needle.png) center/100% 100%;transform-origin:22px 154px;transform:rotate({need:.1f}deg)"></div>
<div class="abs win" style="left:101px;top:356px;width:300px;height:76px;text-align:center;padding-top:5px"><div style="font:700 50px/1 BarlowC;color:{CLS}">930 <span style="font-size:24px;color:#f1e7cf">DPS</span></div><div class=sub style="font-size:12.5px;line-height:1">give or take 11, from 400 fights</div></div>
<div class="abs win" style="left:44px;top:446px;width:414px;height:172px;padding:12px 16px"><h2 style="margin-bottom:5px">Damage by spell</h2>{"".join(f'<div class=row style="height:22px;gap:9px">{ic(k,19,3)}<span style="width:98px;font-size:13.5px;font-weight:500">{a}</span><span class=bar><u style="width:{v/.475}%"></u></span><b style="width:50px;text-align:right;font:700 17px BarlowC">{v}%</b></div>' for a,v,k in SP)}</div>
<div class=abs style="left:484px;top:104px;width:280px">{"".join(f'<div class=row style="height:58px;gap:12px"><span style="width:42px;height:52px;background:url(art/c/switches.png) left center/200% 100%"></span><div class=g><div style="font:600 19px/1.1 BarlowC">{a}</div><div class=sub style="font-size:12.5px">{n}</div></div><span class=lk>Choose</span></div>' for a,n in GR)}</div>
<div class=abs style="left:490px;top:284px;width:270px"><div class=row><span class="g" style="font:600 19px BarlowC">Fight length</span><span class=lk>2 minutes</span></div></div>
<div class="abs btn" style="left:490px;top:318px;width:270px;height:62px;font-size:30px">Run</div>
<div class="abs" style="left:476px;top:386px;width:298px;height:236px;background:url(tape-wide.png) center/100% 100%"></div>
<div class=abs style="left:528px;top:436px;width:192px;color:#3a2a22"><div style="font:700 17px/1 BarlowC;margin-bottom:6px">What each stat is worth</div>{"".join(f'<div class=row style="height:21px;font-size:13px;font-weight:500"><span class=g>{a}</span><b style="font:700 16px BarlowC">{v}</b><span style="width:52px;text-align:right;font-size:11.5px">per {u}</span></div>' for a,v,u,r in ST)}</div></div>"""
page("c-window",css,body,700)

# ---------------- identity boards
MAP="radial-gradient(circle at 35% 40%,#6d8a4c 0 18%,transparent 19%),radial-gradient(circle at 70% 65%,#3f6d86 0 22%,transparent 23%),radial-gradient(circle at 60% 25%,#7d7450 0 14%,transparent 15%),#5b7442"
def btn(d,s,bg,rim): return f'<div style="width:{s}px;height:{s}px;border-radius:50%;background:{rim};display:grid;place-items:center;box-shadow:0 {s*.05}px {s*.12}px #000a"><div style="width:{s*.86}px;height:{s*.86}px;border-radius:50%;background:{bg};display:grid;place-items:center"><div class=bg style="width:{s*.74}px;height:{s*.74}px;background-image:url(art/{d}/minimap.png)"></div></div></div>'
def board(d,bg,rim,dark):
    css="body{font-family:Hanken;color:#ececec;background:#24262a}.c{font:600 15px Hanken;color:#c9ccd2}.li{height:34px;display:flex;align-items:center;gap:10px;padding:0 12px;font-size:14px}.box{background:#15161a;border:1px solid #3a3d44;border-radius:6px}"
    em=lambda s,k="emblem":f'<span class=bg style="width:{s}px;height:{s}px;flex:none;background-image:url(art/{d}/{k}.png)"></span>'
    tile=f"<span style=\"width:26px;height:26px;border-radius:4px;background:{bg};display:grid;place-items:center\">{em(24,'minimap')}</span>"
    body=f"""<div class="abs" style="left:0;top:0;width:1280px;height:360px;background:{dark}"></div>
<div class="abs bg" style="left:70px;top:30px;width:300px;height:300px;background-image:url(art/{d}/emblem.png)"></div>
<div class="abs bg" style="left:440px;top:10px;width:680px;height:340px;background-image:url(art/{d}/wordmark.png)"></div>
<div class="abs c" style="left:40px;top:384px">Minimap button, at game size and enlarged</div>
<div class=abs style="left:50px;top:424px;width:180px;height:180px;border-radius:50%;border:6px solid #8a7a55;background:{MAP}"></div><div class=abs style="left:200px;top:440px">{btn(d,34,bg,rim)}</div>
<div class=abs style="left:276px;top:446px">{btn(d,136,bg,rim)}</div>
<div class="abs c" style="left:464px;top:384px">AddOns list</div>
<div class="abs box" style="left:464px;top:416px;width:370px;padding:8px 0">{"".join(f'<div class=li style="{"background:#2b2e36" if n=="Forever-Sim" else "color:#8f949e"}"><span style="width:14px;height:14px;border:1px solid #888;display:grid;place-items:center;font-size:11px;color:#f2c94c">✓</span>{tile if n=="Forever-Sim" else "<span style=width:24px;height:24px;background:#33363d;border-radius:3px></span>"}<span class=g>{n}</span></div>' for n in ["Another addon","Forever-Sim","Pocket Murloc","Yet another addon"])}</div>
<div class="abs c" style="left:880px;top:384px">In-game options menu</div>
<div class="abs box" style="left:880px;top:416px;width:360px;height:188px;overflow:hidden"><div style="height:112px;background:{dark};display:flex;align-items:center;justify-content:center"><div class=bg style="width:208px;height:104px;background-image:url(art/{d}/wordmark.png)"></div></div><div class=li style="margin-top:4px"><span class=g>Show the minimap button</span><span style="color:#f2c94c">✓</span></div><div class=li><span class=g>Open Forever-Sim</span><span style="background:#3a3d44;border-radius:4px;padding:4px 14px">Open</span></div></div>"""
    page(d+"-logo",css,body,630)
board("a","#2b3a4a","#e3be62","radial-gradient(circle at 25% 40%,#3b5064,#18222e)")
board("b","#0e2f33","#b08045","radial-gradient(circle at 25% 40%,#1d5a5c,#0b2629)")
board("c","#5b1f27","#d2a24a","radial-gradient(circle at 25% 40%,#5b1f27,#211d20)")

# the seven backgrounds, with the Clean lettering
h=open("a2-4.html").read()
for n in range(1,8): open(f"bg-{n}.html","w").write(h.replace("art/a/yard.png",f"art/bg/{n}.png"))

# the moonlit grove with four colour sets: panel top, panel bottom, field, border, accent, on accent, soft text, button hue/sat/val
from PIL import Image
SETS={"1-moon-violet":("#2d2653","#1f1a3d","#130f29","#4a4080","#f2d27a","#221b42","#bdb6da",(258,.62,.95)),
"2-glowing-teal":("#113c43","#0b282e","#061a1e","#23606a","#6fe3d8","#07262a","#a5c8c8",(181,.80,.72)),
"3-deep-moss":("#28351f","#1a2415","#0f160c","#4a5f38","#cfdc6e","#1c2614","#b9c4a6",(92,.62,.62)),
"4-twilight-plum":("#46233f","#2e172c","#1c0d1b","#77416a","#ffb1cf","#3a1a33","#d6b8cb",(328,.68,.82))}
h=open("bg-2.html").read()
src=Image.open("art/a/button.png").convert("RGBA")
for n,(p0,p1,f,bd,ac,on,sub,(hu,sa,va)) in SETS.items():
    H,S,V=src.convert("RGB").convert("HSV").split()
    H=H.point(lambda v:int(((v if v<128 else v-256)*.5+(hu-5)*256/360)%256)); S=S.point(lambda v:int(v*sa)); V=V.point(lambda v:min(255,int(v*va)))
    b=Image.merge("HSV",(H,S,V)).convert("RGB"); b.putalpha(src.getchannel("A")); b.save(f"button-{n}.png")
    x=h
    for a,c in [("linear-gradient(#20303f,#1a2734)",f"linear-gradient({p0},{p1})"),("art/a/button.png",f"button-{n}.png"),("#e3be62",ac),("#b9c2c6",sub),("#3a4b5c",bd),("#101821",f),("#141e2a",f),("#0d151e",f),("#18222e",on),
      ("#7fbf8a","#9583f5"),("#f0ddaa","#4fd6d0"),("#d2a262","#f2d27a"),("#5aa9a0","#e08be0")]:
        assert a in x,(n,a); x=x.replace(a,c)
    open(f"hue-{n}.html","w").write(x)

# logo ideas for the chosen design
for n in (1,2,3):
    board("a","#221b42","#b08045","linear-gradient(90deg,#2d2653f0 0,#2d265399 60%,#1f1a3dcc),url(art/bg/2.png) 50% 62%/cover")
    h=open("a-logo.html").read().replace("art/a/emblem.png",f"art/logo/{n}-emblem.png").replace("art/a/minimap.png",f"art/logo/{n}-small.png").replace("art/a/wordmark.png","art/wm/4.png")
    open(f"lo{n}l-board.html","w").write(h)
