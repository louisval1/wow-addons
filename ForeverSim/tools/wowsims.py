#!/usr/bin/env python3
"""WoWSims Forever's own setups, turned into requests the reference engine reads.

WoWSims (github.com/wowsims/forever, MIT) is the yardstick players compare with, so the standard
character of every build is WoWSims' default for that spec: its gear, talents, rotation, raid buffs,
boss debuffs, consumables and fight. The reference engine (MythicSim) speaks an older form of the
same request, so translate() renames what moved, drops what it has no word for (and says so), and
hands over as bonus stats the stat-only consumables whose numbers it lacks or has out of date.

As a library: compose(), translate(), ws_run(), both().  Paths: WOWSIMS and ENGINE below, or the
environment variables of the same names.  Work files go to WORK.
"""
import copy, json, os, re, subprocess

ENG = os.environ.get("ENGINE", "/root/ref/mythicsim-forever-engine")
WS = os.environ.get("WOWSIMS", "/root/ref/wowsims-forever")
WORK = os.environ.get("WORK", "/tmp/wc/m")
KEEP_RACE = True
# LIGHT: hand WoWSims' rotation to the reference whole (groups, variables, target counts), changing
# only the words it does not know. Off: the older cut-down form the two Hunter presets were made with.
DPET = os.environ.get("DPET", "no")
LIGHT = os.environ.get("ROTATION", "light") != "cut"
os.makedirs(WORK, exist_ok=True)
P = lambda r: r['raid']['parties'][0]['players'][0]
def run(name,r,n=2000,quiet=False):
    r=copy.deepcopy(r); r['simOptions']['iterations']=n
    f=WORK+'/'+name
    json.dump(r,open(f+'.json','w'))
    p=subprocess.run([ENG+'/target/release/forever-engine','sim','--request',f+'.json','--outfile',f+'.out'],capture_output=True,text=True,cwd=ENG)
    if p.returncode!=0: print(name,'REFUSED',(p.stderr or p.stdout)[-400:]); return None
    pl=json.load(open(f+'.out'))['result']['raidMetrics']['parties'][0]['players'][0]
    if not quiet: print(name,round(pl['dps']['avg'],1))
    return pl

def _c(x): 
    return x['const']['val'] if isinstance(x,dict) and list(x.keys())==['const'] and x['const']['val'] in ('true','false') else None
def fold(x):
    if isinstance(x,list): return [fold(v) for v in x]
    if not isinstance(x,dict): return x
    x={k:fold(v) for k,v in x.items()}
    if 'not' in x and len(x)==1:
        c=_c(x['not']['val'])
        if c: return {'const':{'val':'false' if c=='true' else 'true'}}
    for op,absorb,ident in (('and','false','true'),('or','true','false')):
        if op in x and len(x)==1:
            vals=x[op]['vals']
            if any(_c(v)==absorb for v in vals): return {'const':{'val':absorb}}
            vals=[v for v in vals if _c(v)!=ident]
            if not vals: return {'const':{'val':ident}}
            if len(vals)==1: return vals[0]
            return {op:{'vals':vals}}
    return x
def flatten(rot):
    """A WoWSims rotation without variables, groups, notes and constant conditions."""
    rot=copy.deepcopy(rot)
    vars={v['name']:v['value'] for v in rot.pop('valueVariables',[])}
    def sub(x):
        if isinstance(x,dict):
            if 'variableRef' in x and len(x)==1: return sub(copy.deepcopy(vars[x['variableRef']['name']]))
            return {k:sub(v) for k,v in x.items() if k!='notes'}
        if isinstance(x,list): return [sub(v) for v in x]
        return x
    rot=fold(sub(rot)); out=[]
    for it in rot.get('priorityList',[]):
        a=it['action']; c=_c(a.get('condition'))
        if c=='false': continue
        if c=='true': a.pop('condition')
        out.append(it)
    rot['priorityList']=out
    return rot

def light_prep(rot):
    """WoWSims' rotation for the reference, kept whole: variables are written out where they are
    used and constant conditions are folded away (the reference refuses a condition that is a
    constant), in the list and inside the groups; a prepull time that is a formula becomes a
    plain time."""
    rot = copy.deepcopy(rot)
    vars = {v['name']: v['value'] for v in rot.pop('valueVariables', [])}

    def sub(x, depth=0):
        if isinstance(x, dict):
            if 'variableRef' in x and len(x) == 1 and x['variableRef'].get('name') in vars and depth < 20:
                return sub(copy.deepcopy(vars[x['variableRef']['name']]), depth + 1)
            return {k: sub(v, depth) for k, v in x.items() if k != 'notes'}
        if isinstance(x, list):
            return [sub(v, depth) for v in x]
        return x

    def clean(items):
        out = []
        for it in items:
            a = it.get('action') or {}
            c = _c(a.get('condition'))
            if c == 'false':
                continue
            if c == 'true':
                a.pop('condition')
            out.append(it)
        return out

    rot = fold(sub(rot))
    rot['priorityList'] = clean(rot.get('priorityList', []))
    for g in rot.get('groups', []):
        g['actions'] = clean(g.get('actions', []))
    for x in rot.get('prepullActions', []):
        if 'const' not in (x.get('doAtValue') or {}):
            x['doAtValue'] = {'const': {'val': '-2.5s'}}
    return rot


def prep_rot(rot):
    rot=flatten(rot); rot.pop('groups',None)
    pp=[]
    for x in rot.get('prepullActions',[]):
        if 'groupReference' in x['action'] or 'move' in x['action']: continue
        if 'const' not in x['doAtValue']: x['doAtValue']={'const':{'val':'-3s'}}
        pp.append(x)
    rot['prepullActions']=pp
    def strip(x):
        if isinstance(x,dict): return {k:strip(v) for k,v in x.items() if not (k=='interruptIf' and v=={})}
        if isinstance(x,list): return [strip(v) for v in x]
        return x
    rot=strip(rot)
    rot['priorityList']=[x for x in rot['priorityList'] if 'numberTargets' not in json.dumps(x)]
    return rot
def translate(ws, std, name, n=2000):
    """WoWSims request -> reference request; returns (request, dropped fields, result)."""
    r=copy.deepcopy(std); p=copy.deepcopy(ws['raid']['parties'][0]['players'][0])
    if 'rotation' in p and p['rotation'].get('type')=='TypeAPL':
        p['rotation']=light_prep(p['rotation']) if LIGHT else prep_rot(p['rotation'])
    # The addon cannot read racial abilities yet, so the standard character keeps the race it had
    # (WoWSims' default is an Orc, whose Blood Fury would be counted for everyone).
    old_race=std['raid']['parties'][0]['players'][0].get('race')
    if KEEP_RACE and old_race: p['race']=old_race
    r['raid']=copy.deepcopy(ws['raid']); r['raid']['parties'][0]['players'][0]=p
    for k in ('duration','durationVariation'): r['encounter'][k]=ws['encounter'][k]
    # the default raid target stands on Hyjal Summit, where the Natural flasks give their second stat
    zone={z['id']:z['name'] for z in WSDB['zones']}.get(ws['encounter'].get('zoneId'),'')
    if 'Hyjal' in zone or 'Barrow Deeps' in zone: r['encounter']['inHyjal']=True
    dropped=[]
    for _ in range(80):
        r2=copy.deepcopy(r); r2['simOptions']['iterations']=n; f=WORK+'/'+name
        json.dump(r2,open(f+'.json','w'))
        q=subprocess.run([ENG+'/target/release/forever-engine','sim','--request',f+'.json','--outfile',f+'.out'],capture_output=True,text=True,cwd=ENG)
        if q.returncode==0: return r,dropped,json.load(open(f+'.out'))['result']['raidMetrics']['parties'][0]['players'][0]
        msg=(q.stderr or q.stdout)
        m=re.search(r'proto\.RaidSimRequest\.([\w\.\[\]]+): unknown field \\?"(\w+)',msg)
        if not m:
            # a value of a list the reference does not have (a newer pet trait, say): the field goes
            e=re.search(r'proto\.RaidSimRequest\.([\w\.\[\]]+)\.(\w+): unknown enum value',msg)
            if e: m=e
        if not m: return r,dropped+['STOP: '+msg[-300:]],None
        path=re.findall(r'(\w+)(?:\[(\d+)\])?',m.group(1)); x=r
        cam=lambda k: re.sub(r'_(\w)',lambda q:q.group(1).upper(),k)
        for key,idx in path:
            x=x[key] if key in x else x[cam(key)]
            if idx!='': x=x[int(idx)]
        f=m.group(2) if m.group(2) in x else cam(m.group(2))
        dropped.append(m.group(1).split('players[0].')[-1]+'.'+f+'='+json.dumps(x[f])[:60]); del x[f]
    return r,dropped,None

CONS={}
for _l in open(ENG+'/data/consumables.jsonl'):
    if _l.strip():
        _d=json.loads(_l); CONS[_d['id']]=_d
def map_cons(c):
    """WoWSims consumables -> the reference's fields; returns (consumables, what has no place)."""
    out={}; lost=[]
    for k,v in c.items():
        if k in ('extraIds','elixirIds','resourcePotId','offensivePotId'): continue
        out[k]=v
    ids=list(c.get('elixirIds',[]))+list(c.get('extraIds',[]))+[c[k] for k in ('resourcePotId','offensivePotId') if c.get(k)]
    for i in ids:
        d=CONS.get(i); t=d and d.get('type')
        if i==12217: out['dragonbreathChili']=True; continue
        if not t or t=='ConsumableTypeOther': lost.append(i); continue
        key=t[len('ConsumableType'):]; key=key[0].lower()+key[1:]+'Id'
        if key=='potionId': key='potId'
        if key in out: lost.append(i); continue
        out[key]=i
        if key=='potId': out['potions']=[i]
    if out.get('conjuredId'): out['conjuredItems']=[out['conjuredId']]
    return out,lost
_translate0=translate
def translate(ws, std, name, n=2000):
    ws=copy.deepcopy(ws); p=ws['raid']['parties'][0]['players'][0]
    p['consumables'],lost=map_cons(p.get('consumables',{}))
    r=copy.deepcopy(std)
    for tries in range(30):
        r,d,pl=_translate0(ws,std,name,n)
        if pl or not d or 'expected a bool, found a number' not in d[-1]: break
        m=re.search(r'RaidSimRequest\.([\w\.\[\]]+): expected a bool',d[-1]); path=re.findall(r'(\w+)(?:\[(\d+)\])?',m.group(1)); x=ws
        for key,idx in path[:-1]:
            x=x[key] if key in x else x[re.sub(r'_(\w)',lambda q:q.group(1).upper(),key)]
            if idx!='': x=x[int(idx)]
        last=re.sub(r'_(\w)',lambda q:q.group(1).upper(),path[-1][0]); x[last]=bool(x[last])
    return r,['no place: %d'%i for i in lost]+d,pl

TRI={0:None,1:'TristateEffectRegular',2:'TristateEffectImproved',True:'TristateEffectRegular'}
RAID_TO={'arcaneIntellect':('raid','arcaneBrilliance',bool),'markOfTheWild':('raid','giftOfTheWild',bool),
 'powerWordFortitude':('raid','prayerOfFortitude',bool),
 'strengthOfEarthTotem':('party','strengthOfEarthTotem',bool),'graceOfAirTotem':('party','graceOfAirTotem',bool),
 'windfuryTotem':('party','windfuryTotem',bool),'flametongueTotem':('party','flametongueTotem',bool),
 'battleShout':('party','battleShout','tri'),'trueshotAura':('party','trueshotAura',bool),
 'leaderOfThePack':('party','leaderOfThePack',bool),'moonkinAura':('party','moonkinAura',bool)}
_translate1=translate
def translate(ws, std, name, n=2000):
    ws=copy.deepcopy(ws); raid=ws['raid']; rb=raid.setdefault('buffs',{}); pb=raid['parties'][0].setdefault('buffs',{})
    for k,(where,to,typ) in RAID_TO.items():
        if k in rb:
            v=rb.pop(k); v=TRI.get(v,'TristateEffectImproved') if typ=='tri' else bool(v)
            if v: (rb if where=='raid' else pb)[to]=v
    if isinstance(pb.get('manaSpringTotem'),int): pb['manaSpringTotem']=TRI[pb['manaSpringTotem']]
    return _translate1(ws,std,name,n)

def ws_run(name,req,n=4000):
    r=copy.deepcopy(req); r['simOptions']={'iterations':n,'randomSeed':'101'}; r['type']='SimTypeIndividual'
    f=WORK+'/ws_'+name; json.dump(r,open(f+'.json','w'))
    q=subprocess.run([WS+'/bin/wowsimcli','sim','--infile',f+'.json','--outfile',f+'.out'],capture_output=True,text=True,cwd=WS)
    if q.returncode!=0: print('WS FAIL',(q.stderr or q.stdout)[-300:]); return None
    return json.load(open(f+'.out'))['raidMetrics']['parties'][0]['players'][0]
def both(name,req,std,n=4000):
    a=ws_run(name,req,n); r,d,b=translate(req,std,'rf_'+name,n)
    x=a and a['dps']['avg']; y=b and b['dps']['avg']
    print(name.ljust(22),'WS %7.1f  REF %7.1f  %+5.1f%%'%(x or 0,y or 0,(y/x-1)*100 if x and y else 0), [s for s in d if 'MaxMs' not in s and 'missedWeaves' not in s])
    return a,b

WSDB=json.load(open(WS+'/assets/database/db.json')); WCONS={c['id']:c for c in WSDB['consumables']}
# WoWSims stat place -> the reference's places
STATMAP={0:[0],1:[1],2:[2],3:[3],4:[4],5:[5],6:[6],7:[7],8:[8],9:[9],10:[10],11:[11],12:[15],13:[16],14:[17],15:[18],16:[19],
         17:[20,12],18:[21,13],19:[22,14],20:[23],21:[24],22:[25],23:[26],24:[27],25:[28],26:[29],27:[30],28:[31],29:[32],30:[33],31:[34]}
RAID_ZONE=16597
def ws_plain_stats(cid):
    """Stats a WoWSims consumable gives in the default raid zone, in the reference's places; None when it does more than stats."""
    c=WCONS.get(cid)
    if not c: return None
    out=[0.0]*41
    def add(us):
        for i,v in enumerate((us or {}).get('stats',[])):
            if v:
                for j in STATMAP.get(i,[]): out[j]+=v
    add(c.get('unitStats')); add((c.get('temporaryEnchant') or {}).get('unitStats'))
    for z in c.get('zoneStats',[]):
        if RAID_ZONE in z['zoneIds']: add(z['unitStats'])
    return out
def ref_stats(cid):
    d=CONS.get(cid); return [float(x) for x in d['stats']]+[0.0]*(41-len(d['stats'])) if d and d.get('stats') else None
_translate2=translate
def translate(ws, std, name, n=2000):
    """Adds what the reference cannot be told directly: Hunter's Mark the rotation casts, and stat-only
    consumables whose numbers the reference lacks or has out of date (as bonus stats)."""
    ws=copy.deepcopy(ws); p=ws['raid']['parties'][0]['players'][0]; notes=[]
    if '"spellId": 14325' in json.dumps(p.get('rotation',{})): ws['raid'].setdefault('debuffs',{})['huntersMark']=True
    if '"spellId": 20308' in json.dumps(p.get('rotation',{})):
        # the paladin judges the Crusader itself before the pull; the reference takes it as a debuff
        ws['raid'].setdefault('debuffs',{})['judgementOfTheCrusader']=True; notes.append('Judgement of the Crusader as a boss debuff')
    co=p.get('hunter',{}).get('options',{}).get('classOptions')
    if co and co.get('quiverBonus')=='AncientSinewWrappedLamina': co['quiverBonus']='Speed15'
    wo=(p.get('dpsWarrior') or p.get('warrior') or {}).get('options',{}).get('classOptions')
    if wo and wo.pop('stanceSnapshot',None): notes.append('warrior stance snapshot turned off (the reference has none)')
    po=(p.get('dpsPriest') or {}).get('options',{}).get('classOptions')
    if po and po.get('preShadowform') and '"spellId": 15473' in json.dumps(p.get('rotation',{}).get('prepullActions',[])):
        # the rotation casts Shadowform before the pull itself; the reference would count it twice
        po['preShadowform']=False; notes.append('Shadowform comes from the prepull cast alone')
    c=p.get('consumables',{}); bonus=[0.0]*41
    for key in ('foodId','mhImbueId','ohImbueId'):
        cid=c.get(key)
        if not cid: continue
        w=ws_plain_stats(cid); r=ref_stats(cid) or [0.0]*41
        if w is None: notes.append('unknown to WoWSims: %s %d'%(key,cid)); continue
        if cid not in CONS and key in ('mhImbueId','ohImbueId') and not any(w): continue
        d=[a-b for a,b in zip(w,r)]
        if any(abs(x)>1e-9 for x in d):
            bonus=[a+b for a,b in zip(bonus,d)]; notes.append('as bonus stats: %s %s'%(key,WCONS[cid]['name']))
    if any(bonus):
        bs=p.setdefault('bonusStats',{}); old=bs.get('stats') or []
        old=[0.0]*41   # WoWSims' own bonus stats use other places; none of the presets carries any
        bs.clear(); bs['stats']=[a+b for a,b in zip(old,bonus)]
    else: p.pop('bonusStats',None)
    p.pop('itemSwap',None)
    r,d,pl=_translate2(ws,std,name,n); return r,notes+d,pl

POISON_IMBUE = {"Instant": 26891, "Deadly": 27186, "Wound": 27188}
_translate3 = translate


def translate(ws, std, name, n=2000):
    """Forever's class weapon imbues, which WoWSims lists beside the stone or oil on the weapon.

    A Rogue's poison takes the reference's one imbue per hand, and the stone under it is counted
    as bonus stats. A Mage's scroll and a Warlock's stone are class options in the reference.
    Goblin Sapper Charge is a switch there, not an item id."""
    ws = copy.deepcopy(ws)
    p = P(ws)
    c = p.setdefault("consumables", {})
    notes, extra = [], [0.0] * 41
    for hand in ("mh", "oh"):
        wid = c.pop(hand + "WeaponImbueId", None)
        if not wid:
            continue
        label = WCONS[wid]["name"]
        kind = label.split()[0]
        if "Poison" in label and kind in POISON_IMBUE:
            stone = c.get(hand + "ImbueId")
            c[hand + "ImbueId"] = POISON_IMBUE[kind]
            if stone:
                w = ws_plain_stats(stone)
                if w and any(w):
                    extra = [a + b for a, b in zip(extra, w)]
                    notes.append("as bonus stats: %s under the poison" % WCONS[stone]["name"])
                else:
                    notes.append("not counted: %s under the poison" % WCONS[stone]["name"])
        elif "Scroll of Imbue" in label and "mage" in p:
            p["mage"].setdefault("options", {}).setdefault("classOptions", {})["staffImbueId"] = wid
        elif "stone" in label and "warlock" in p:
            p["warlock"].setdefault("options", {}).setdefault("classOptions", {})["weaponStone"] = \
                "Firestone" if "Firestone" in label else "Spellstone"
        else:
            notes.append("no place: weapon imbue %s" % label)
    if "warlock" in p:
        notes += warlock_options(p["warlock"].setdefault("options", {}).setdefault("classOptions", {}), talent_ranks("ClassWarlock", p.get("talentsString", "")))
        # elixirs and scrolls that find their place in the reference already taken: their stats
        for cid in map_cons(c)[1]:
            w = ws_plain_stats(cid)
            if w and any(w) and WCONS[cid].get("type") != 1:   # 1: a potion, whose stats do not last
                pseudo = (WCONS[cid].get("unitStats") or {}).get("pseudoStats") or []
                if len(pseudo) > 15 and pseudo[15]:            # spell crit given as a percentage
                    w[13] += pseudo[15] * 14
                extra = [a + b for a, b in zip(extra, w)]
                notes.append("as bonus stats: %s" % WCONS[cid]["name"])
    c.pop("swapMhImbueId", None)
    if 10646 in (c.get("extraIds") or []):
        c["extraIds"] = [i for i in c["extraIds"] if i != 10646]
        c["goblinSapper"] = True
    debuffs = ws["raid"].get("debuffs") or {}
    for k, v in list(debuffs.items()):
        if isinstance(v, str) and k == "judgementOfTheCrusader":
            debuffs[k] = True
    if (p.get("rotation") or {}).get("priorityList"):
        # variables first, so that a talent question inside one is answered too
        rot = flatten(p["rotation"]) if False else p["rotation"]
        p["rotation"], more = adapt_rotation(rot, ws)
        notes += more
    r, d, pl = _translate3(ws, std, name, n)
    if any(extra) and pl:
        bs = P(r).setdefault("bonusStats", {})
        old = bs.get("stats") or [0.0] * 41
        bs["stats"] = [a + b for a, b in zip(old + [0.0] * (41 - len(old)), extra)]
        pl = run(name + "-stone", r, n, quiet=True)
    return r, notes + d, pl


_TREES = {}


CURSE_OF_THE_ELEMENTS = 1311680
DEMONIC_SACRIFICE, DEMONIC_PACT = 18788, 425464


def warlock_options(o, ranks):
    """WoWSims' Warlock class options under the reference's names; returns notes."""
    # The curse: the first of WoWSims' list, the Elements, is what no answer means there.
    curse = o.get("curseOptions") or "Elements"
    if curse in ("NoCurse", "Weakness", 4, 5):
        o.pop("curseOptions", None)
    else:
        o["curseOptions"] = {3: "Recklessness"}.get(curse, curse)
    # The demon sacrificed before the pull (WoWSims' resolveSacrifice): with Demonic Pact another one
    # stands beside its buff, without it no demon is out.
    gone = o.pop("sacrificedDemon", None)
    if gone and gone != "NoSummon" and ranks.get(DEMONIC_SACRIFICE):
        if ranks.get(DEMONIC_PACT):
            o["pactSacrifice"] = gone
        else:
            o["summon"], o["sacrificeSummon"] = gone, True
    if o.pop("soulShards", None):
        return ["Soul Shards are not counted (WoWSims carries 32, more than a fight uses)"]
    return []


def talent_ranks(cls, talents):
    """{talent spell id: points} for a WoWSims talents string ("5-3050-505")."""
    name = cls.replace("Class", "").lower()
    if name not in _TREES:
        _TREES[name] = json.load(open("%s/ui/sim/talents/trees/%s.json" % (WS, name)))
    out = {}
    for tree, digits in zip(_TREES[name], (talents or "").split("-") + ["", "", ""]):
        for i, t in enumerate(tree["talents"]):
            out[t["spellId"]] = int(digits[i]) if i < len(digits) else 0
    return out


def _num(x):
    if isinstance(x, dict) and list(x.keys()) == ["const"]:
        v = x["const"]["val"]
        try:
            return float(v)
        except (TypeError, ValueError):
            return None
    return None


_CMP = {"OpEq": lambda a, b: a == b, "OpNe": lambda a, b: a != b, "OpGe": lambda a, b: a >= b,
        "OpGt": lambda a, b: a > b, "OpLe": lambda a, b: a <= b, "OpLt": lambda a, b: a < b}


def adapt_rotation(rot, ws):
    """Words of WoWSims' rotations the reference does not know, answered from the request itself.

    Talent questions are answered from the talents string, potion questions from the consumables,
    the target's kind from the encounter. What asks about a cast in progress is answered "no":
    the reference only looks at the rotation between casts. Returns (rotation, notes)."""
    p = P(ws)
    ranks = talent_ranks(p.get("class", ""), p.get("talentsString", ""))
    c = p.get("consumables", {})
    potion = c.get("resourcePotId") or c.get("offensivePotId")
    target = (ws.get("encounter", {}).get("targets") or [{}])[0]
    notes = set()
    yes = lambda b: {"const": {"val": "true" if b else "false"}}
    options = ((p.get("warlock") or {}).get("options") or {}).get("classOptions") or {}
    # no curse option means Curse of the Elements (the first of WoWSims' list), not "no curse"
    curse = bool(p.get("warlock")) and options.get("curseOptions") not in ("NoCurse", 4)
    # the Elements are named outright, so the addon's engine needs no word for "the assigned curse"
    curse_id = CURSE_OF_THE_ELEMENTS if curse and options.get("curseOptions") in (None, 0, "Elements") else None
    groups = {g.get("name"): g for g in rot.get("groups", [])}
    used_groups = {(it.get("action") or {}).get("groupReference", {}).get("groupName")
                   for it in rot.get("priorityList", []) if not it.get("hide")}

    def walk(x):
        if isinstance(x, list):
            return [walk(v) for v in x]
        if not isinstance(x, dict):
            return x
        if len(x) == 1:
            k, v = next(iter(x.items()))
            if k in ("talentIsKnown", "talentRank"):
                sid = (v.get("talentId") or {}).get("spellId")
                if sid not in ranks:
                    notes.add("talent %s not found in WoWSims' trees: taken as not learned" % sid)
                n = ranks.get(sid, 0)
                return yes(n > 0) if k == "talentIsKnown" else {"const": {"val": str(n)}}
            if k == "spellInRange":
                # only hunters ask: a shot is in range outside the dead zone (8 yards)
                dist = {"unitDistance": {"sourceUnit": {"type": "Self"}}}
                if p.get("class") != "ClassHunter":
                    # a melee strike reaches 5 yards, Judgement 10
                    reach = "10" if (v.get("spellId") or {}).get("spellId") == 20271 else "5"
                    notes.add("spellInRange read from the distance to the target")
                    return {"cmp": {"op": "OpLe", "lhs": dist, "rhs": {"const": {"val": reach}}}}
                notes.add("spellInRange read as 8 yards or more from the target")
                return {"cmp": {"op": "OpGe", "lhs": dist, "rhs": {"const": {"val": "8"}}}}
            if k in ("spellIsCasting", "spellIsHitCapped", "targetIsBleedImmune"):
                notes.add("answered no: " + k)
                return yes(False)
            if k in ("warlockAssignedCurseIsActive", "warlockAssignedCurseIsActiveOnAllTargets") and not curse:
                return yes(False)      # no curse assigned in Forever's presets: the banes are cast directly
            if k in ("warlockAssignedCurseIsActive", "warlockAssignedCurseIsActiveOnAllTargets") and curse_id:
                return {"auraIsActive": {"sourceUnit": {"type": "CurrentTarget"}, "auraId": {"spellId": curse_id}}}
            if k == "warlockAssignedCurseIsActiveOnAllTargets":
                return {"warlockAssignedCurseIsActive": {"targetUnit": {"type": "CurrentTarget"}}}
            if k == "warlockIsAssignedCurse" and v.get("curseType") == "NoCurse":
                return yes(not curse)
            if k == "warlockAssignedCurseIsActive" and not v.get("targetUnit"):
                return {k: {"targetUnit": {"type": "CurrentTarget"}}}
            if k == "warlockBaneIsActiveOnAllTargets":
                return {"or": {"vals": [{"dotIsActive": {"spellId": {"spellId": 11713, "rank": 6}}},
                                        {"dotIsActive": {"spellId": {"spellId": 603}}}]}}
            if k == "auraIsActiveOnAnyTarget":
                return {"auraIsActive": dict(v, sourceUnit={"type": "CurrentTarget"})}
            if k == "actionGroupUsed":
                # a switch group counts as used when a shown line of the list names it
                return yes(v.get("name") in used_groups)
            if k == "targetIsMobType":
                return yes(v.get("mobType") == target.get("mobType"))
            if k == "timeUntilTargetDies":
                return {"remainingTime": {}}
            if k == "selectedPotion":
                return yes((v.get("potionId") or {}).get("itemId") == potion)
            if k == "selectedConjured":
                return yes((v.get("conjuredId") or {}).get("itemId") == c.get("conjuredId"))

            if k == "cmp":
                if any(isinstance(v.get(side), dict) and "spellExpectedDpet" in v[side] for side in ("lhs", "rhs")):
                    # which of two spells does more per second of casting: the reference cannot ask
                    notes.add("answered %s: a comparison of expected damage per cast time" % DPET)
                    return yes(DPET == "yes")
                v = walk(v)
                a, b = _num(v.get("lhs")), _num(v.get("rhs"))
                if a is not None and b is not None and v.get("op") in _CMP:
                    return yes(_CMP[v["op"]](a, b))
                return {"cmp": v}
        out = {}
        for k, v in x.items():
            if k == "includeReactionTime":
                continue
            out[k] = {"const": {"val": "0ms"}} if (k == "maxOverlap" and v == {}) else walk(v)
        return out

    rot = walk(copy.deepcopy(rot))
    # the reference has one potion place; WoWSims has a resource and an offensive one
    live = "OtherActionResourcePotion" if c.get("resourcePotId") else "OtherActionOffensivePotion"

    def potions(x):
        if isinstance(x, list):
            return [potions(v) for v in x]
        if isinstance(x, dict):
            if x.get("otherId") in ("OtherActionResourcePotion", "OtherActionOffensivePotion"):
                return dict(x, otherId="OtherActionPotion")
            return {k: potions(v) for k, v in x.items()}
        return x

    def keep(it):
        a = it.get("action", {})
        if LIGHT and not a:
            # a switch: a group whose only line does nothing, there to be asked about with
            # actionGroupUsed. The reference wants an action in it, so it gets one that never fires.
            it["action"] = {"condition": {"cmp": {"op": "OpLt", "lhs": {"currentTime": {}}, "rhs": {"const": {"val": "-1000s"}}}},
                            "wait": {"duration": {"const": {"val": "1s"}}}}
            return True
        if LIGHT:
            other = ((a.get("castSpell") or {}).get("spellId") or {}).get("otherId")
            if other in ("OtherActionResourcePotion", "OtherActionOffensivePotion") and other != live:
                notes.add("dropped: the second potion line (the reference has one potion place)")
                return False
            if "castWarlockAssignedCurse" in a and not curse:
                return False
            if "castWarlockAssignedCurse" in a and curse_id:
                a.pop("castWarlockAssignedCurse")
                a["castSpell"] = {"spellId": {"spellId": curse_id}}
            if "changeTarget" in a:
                return False           # one boss: there is no other target to turn to
            walk = a.get("sequence") or {}
            moves = [x for x in walk.get("actions", []) if "move" in x]
            if moves:
                # "walk in, judge on the way, seal again" as one named sequence: the reference takes
                # the walk alone, and the lines below it cast the rest once in reach
                a.pop("sequence")
                a.pop("condition", None)
                a["move"] = moves[0]["move"]
                notes.add("a walk-in sequence became its walk")
            seq = a.get("strictSequence")
            kinds = [next(iter(x)) for x in (seq or {}).get("actions", []) if x]
            if seq and "channelSpell" in kinds and kinds[0] == "castSpell":
                # "cast this, then channel that" as one step: the reference takes the cast, and the
                # channel is the group's next line
                a.pop("strictSequence")
                a["castSpell"] = seq["actions"][0]["castSpell"]
                notes.add("a cast-then-channel sequence became its first cast")
            if seq and len(seq.get("actions", [])) == 1 and "waitUntil" in seq["actions"][0]:
                # a wait wrapped in a sequence of one: the reference takes the bare wait
                a.pop("strictSequence")
                a["waitUntil"] = seq["actions"][0]["waitUntil"]
        if it.get("hide") and not LIGHT:
            return False
        if "petAttack" in a:
            notes.add("dropped: pet attack order")
            return False
        sid = (a.get("castSpell") or {}).get("spellId") or {}
        if not LIGHT and ("otherId" in sid or "itemId" in sid):
            # potions, runes and explosives: the reference uses the request's consumables by itself
            notes.add("dropped: item or potion line, left to the engine's own use of consumables")
            return False
        return True

    for g in rot.get("groups", []):
        g["actions"] = [it for it in g.get("actions", []) if keep(it)]
    if LIGHT:
        # a prepull step that names a group: the group's plain casts, each at that time
        pre = []
        for it in rot.get("prepullActions", []):
            ref = (it.get("action") or {}).get("groupReference")
            if not ref:
                pre.append(it)
                continue
            for member in (groups.get(ref.get("groupName")) or {}).get("actions", []):
                cast = (member.get("action") or {}).get("castSpell")
                if cast:
                    pre.append({"action": {"castSpell": cast}, "doAtValue": copy.deepcopy(it.get("doAtValue"))})
            notes.add("a prepull group became its plain casts")
        if "prepullActions" in rot:
            rot["prepullActions"] = pre
    for part in ("prepullActions", "priorityList"):
        kept = [it for it in rot.get(part, []) if keep(it)]
        if LIGHT:
            kept = potions(kept)
        if part in rot:
            rot[part] = kept
    if LIGHT:
        rot = potions(rot)

        def channels(x):
            # one boss: a channel "on the target" is a channel on the current target
            if isinstance(x, list):
                return [channels(v) for v in x]
            if isinstance(x, dict):
                # the reference walks without looking again on the way
                if isinstance(x.get("move"), dict):
                    if x["move"].pop("recheckWhileMoving", None) and "condition" in x:
                        # "walk unless my shot's windup is near" is asked again at every step in
                        # WoWSims; asked once it never lets the walk start. The Survival hunter
                        # who ran out to sting walks back once the sting is on (or mana is gone).
                        x["condition"] = {"or": {"vals": [
                            {"dotIsActive": {"spellId": {"spellId": 13555, "rank": 8}}},
                            {"cmp": {"op": "OpLt", "lhs": {"currentManaPercent": {}}, "rhs": {"const": {"val": "10%"}}}}]}}
                ch = x.get("channelSpell")
                if isinstance(ch, dict) and (ch.get("target") or {}).get("type") in ("Target", "CurrentTarget"):
                    ch.pop("target")
                cast = x.get("castSpell")
                if isinstance(cast, dict) and (cast.get("target") or {}).get("type") in ("Target", "CurrentTarget", "NextTarget", "PreviousTarget"):
                    cast.pop("target")
                if isinstance(cast, dict) and "otherId" in (cast.get("spellId") or {}) and (cast.get("target") or {}).get("type") == "Self":
                    cast.pop("target")
                # WoWSims now tags the main hand's part of a spell 14 and the off hand's 15; the
                # reference still has them as 1 and 2
                # the party's Windfury Totem: aura 10612 in WoWSims, still 25587 in the reference
                if x.get("spellId") == 10612 and x.get("tag") == -1:
                    x["spellId"] = 25587
                if isinstance(x.get("spellId"), int) and x.get("tag") in (14, 15):
                    x["tag"] = x["tag"] - 13
                if x.get("type") in ("Target", "NextTarget", "PreviousTarget") and not x.get("index") and set(x) <= {"type", "index"}:
                    return {"type": "CurrentTarget"}
                return {k: channels(v) for k, v in x.items()}
            return x
        rot = channels(rot)
    return rot, sorted(notes)


OWN_BUFFS = {
    "ClassWarrior": ("battleShout", "sunderArmor"),
    "ClassDruid": ("leaderOfThePack", "moonkinAura", "faerieFire"),
    "ClassHunter": ("trueshotAura", "huntersMark"),
    "ClassShaman": ("strengthOfEarthTotem", "graceOfAirTotem", "windfuryTotem", "manaSpringTotem", "flametongueTotem"),
    "ClassPaladin": ("judgementOfWisdom", "judgementOfTheCrusader", "sanctityAura"),
    "ClassWarlock": ("curseOfElements", "curseOfRecklessness", "curseOfShadow", "bloodPact"),
    "ClassRogue": ("exposeArmor",),
    "ClassPriest": ("shadowWeaving",),
}


def setup_only(build, std, name, n=2000):
    """The addon's own standard character with WoWSims' fight setup for that spec.

    Raid buffs, boss debuffs, the player's own buffs, consumables and the fight length come from
    WoWSims' defaults; gear, talents, class options and the rotation stay, because the reference
    cannot run WoWSims' rotation for this spec yet."""
    ws = standard(build)
    mine, theirs = copy.deepcopy(P(std)), P(ws)
    for k in ("consumables", "buffs"):
        if k in theirs:
            mine[k] = copy.deepcopy(theirs[k])
        else:
            mine.pop(k, None)
    mine.pop("rotation", None)
    for field in ("mage", "warlock"):
        if field in theirs and field in mine:
            pass   # class options stay the addon's: the imbue layer adds what the consumables name
    ws["raid"]["parties"][0]["players"][0] = mine
    r, d, _ = translate(ws, std, name + "-probe", 20)
    P(r)["rotation"] = copy.deepcopy(P(std)["rotation"])
    # What a class brings itself is not among WoWSims' raid defaults for it: its rotation casts
    # it. The addon's rotation does not, so the standard character keeps those as it had them.
    own = OWN_BUFFS.get(P(std).get("class", ""), ())
    places = (("raid", lambda q: q["raid"].setdefault("buffs", {})),
              ("party", lambda q: q["raid"]["parties"][0].setdefault("buffs", {})),
              ("debuffs", lambda q: q["raid"].setdefault("debuffs", {})))
    for label, at in places:
        was, now = at(copy.deepcopy(std)), at(r)
        for k in own:
            if k in was and k not in now:
                now[k] = was[k]
                d.append("kept its own: %s" % k)
    return r, [x for x in d if not x.startswith("STOP")], run(name, r, n, quiet=True)


def like_weapon(item_id):
    """A weapon the reference knows with the same speed and the nearest damage, or None."""
    theirs = next((i for i in json.load(open(WS + "/assets/database/db.json"))["items"] if i["id"] == item_id), None)
    if not theirs or not theirs.get("weaponSpeed"):
        return None
    opt = theirs["scalingOptions"]["0"]
    lo, hi = opt.get("weaponDamageMin", 0), opt.get("weaponDamageMax", 0)
    best = None
    for line in open(os.path.join(ENG, "data", "items.jsonl")):
        if '"ItemTypeWeapon"' not in line:
            continue
        it = json.loads(line)
        o = (it.get("scaling_options") or {}).get("0") or {}
        if it.get("weapon_speed") != theirs["weaponSpeed"] or not o.get("weapon_damage_max"):
            continue
        if ("TwoHand" in it.get("hand_type", "")) != (theirs.get("handType") == 4):
            continue
        off = abs(o.get("weapon_damage_min", 0) - lo) + abs(o["weapon_damage_max"] - hi)
        if best is None or off < best[0]:
            best = (off, it["id"])
    return best and best[1]


_translate4 = translate


def translate(ws, std, name, n=2000):
    """An item of WoWSims' preset the reference does not have yet: the standard character's own
    item stays in that slot, and the notes say so."""
    ws = copy.deepcopy(ws)
    extra = []
    for _ in range(5):
        r, d, pl = _translate4(ws, std, name, n)
        m = re.search(r"no item with id (\d+)", "; ".join(d))
        if pl or not m:
            return r, extra + d, pl
        missing = int(m.group(1))
        theirs = P(ws)["equipment"]["items"]
        slot = next((i for i, it in enumerate(theirs) if it and it.get("id") == missing), None)
        if slot is None:
            return r, extra + d, pl
        twin = like_weapon(missing)
        theirs[slot] = dict({k: v for k, v in theirs[slot].items() if k != "id"}, id=twin) if twin else {}
        extra.append("item %d is not in the reference: %s" % (
            missing, "item %d, a weapon of the same damage and speed, stands in" % twin if twin else "slot left empty"))
    return r, extra + d, pl


def siml(path):
    return json.loads(subprocess.run([WS+'/bin/wowsimcli','siml','parse','-json',path],capture_output=True,text=True).stdout)
def compose(defaults, build=None):
    """A WoWSims request from a spec's defaults and one of its builds."""
    p=copy.deepcopy(defaults['player'])
    if build:
        for k,v in build.get('player',{}).items(): p[k]=v
    src=build if build and 'raidBuffs' in build else defaults
    return {'raid':{'parties':[{'players':[p],'buffs':copy.deepcopy((build or {}).get('partyBuffs',defaults.get('partyBuffs',{})))}],
                    'buffs':copy.deepcopy(src.get('raidBuffs',{})),'debuffs':copy.deepcopy((build if build and 'debuffs' in build else defaults).get('debuffs',{}))},
            'encounter':copy.deepcopy(defaults['encounter'])}


# The reference keeps one rank of each spell, the highest the character knows, and reads any other
# rank in a rotation as that one. known_ranks() rewrites a rotation the same way, so that the addon's
# rotation reader meets only spells the data holds.
def ladders():
    by_id = {}
    for root, _, files in os.walk(os.path.join(ENG, "src/classes")):
        for f in files:
            if f.endswith(".rs"):
                for m in re.finditer(r"Ladder::ranked\(&\[([0-9,\s]+)\]\)", open(os.path.join(root, f)).read()):
                    ids = [int(x) for x in m.group(1).replace("\n", " ").split(",") if x.strip()]
                    for i in ids:
                        by_id.setdefault(i, ids)
    return by_id


def known_ranks(rotation, known_ids):
    """The rotation with each spell id the character lacks replaced by the rank of it that it has."""
    by_id = ladders()

    def walk(x):
        if isinstance(x, dict):
            i = x.get("spellId")
            if isinstance(i, int) and i not in known_ids:
                twin = [j for j in by_id.get(i, []) if j in known_ids]
                if twin:
                    x = dict(x, spellId=twin[-1])
                    x.pop("rank", None)
            return {k: walk(v) for k, v in x.items()}
        if isinstance(x, list):
            return [walk(v) for v in x]
        return x
    return walk(rotation)


# ---------------------------------------------------------------------------------------------
# Which WoWSims setup stands for each of the addon's builds.
#   ("siml", spec folder, build file or None)       defaults.siml of the spec, with one of its builds
#   ("ts", spec folder, name of the preset build)   the spec's defaults from spec.ts, with a preset
#   ("json", spec folder, build file)                a whole build file
# The dumps of spec.ts and presets.ts come from tools/wowsims_dump.js (DUMPS folder).
DUMPS = os.environ.get("DUMPS", "/root/simwork/wsdump")
BUILDS = {
    "mm-hunter": ("siml", "hunter/dps", "mm"),
    "bm-hunter": ("siml", "hunter/dps", "bm"),
    "sv-hunter": ("siml", "hunter/dps", "sv_melee"),
    "arcane-mage": ("ts", "mage/dps", "ArcaneBuild"),
    "fire-mage": ("ts", "mage/dps", "FireBuild"),
    "frost-mage": ("ts", "mage/dps", "FrostIncinBuild"),
    "fury-warrior": ("ts", "warrior/dps", "BiSFuryBuild", "FURY_DEFAULT_ROTATION"),
    "arms-warrior": ("ts", "warrior/dps", "BiSArmsBuild", "ARMS_DEFAULT_ROTATION"),
    "combat-rogue": ("ts", "rogue/dps", "PRESET_BUILD_COMBAT_SS_BIS", "DEFAULT_APL"),
    "assassination-rogue": ("ts", "rogue/dps", "PRESET_BUILD_MUTILATE_ASN_BIS", "DEFAULT_APL"),
    "subtlety-rogue": ("ts", "rogue/dps", "PRESET_BUILD_HEMO_SF_BIS", "DEFAULT_APL"),
    "affliction-warlock": ("json", "warlock/dps", "aff_wrack"),
    "demonology-warlock": ("json", "warlock/dps", "demo_shadow_brand"),
    "destruction-warlock": ("json", "warlock/dps", "destro"),
    "balance-druid": ("siml", "druid/balance", None),
    "feral-druid": ("ts", "druid/feralcat", None, "JVMES_APL"),
    "shadow-priest": ("siml", "priest/dps", None),
    "elemental-shaman": ("siml", "shaman/elemental", None),
    "enhancement-shaman": ("siml", "shaman/enhancement", None),
    "ret-paladin": ("siml", "paladin/retribution", "unsealed_wrath"),
}
_ENCOUNTER = None


def default_encounter():
    global _ENCOUNTER
    if _ENCOUNTER is None:
        _ENCOUNTER = siml(WS + "/ui/specs/hunter/dps/defaults.siml")["encounter"]
    return copy.deepcopy(_ENCOUNTER)


def _other(p, other):
    for k, to in (("reactionTime", "reactionTimeMs"), ("reactionTimeMax", "reactionTimeMaxMs"),
                  ("channelClipDelay", "channelClipDelayMs"), ("channelClipDelayMax", "channelClipDelayMaxMs")):
        if k in other:
            p[to] = other[k]
    for k in ("distanceFromTarget", "profession1", "profession2", "race", "isMainTank", "inFrontOfTarget"):
        if k in other:
            p[k] = other[k]


CLASS_OF = {"hunter": "Hunter", "mage": "Mage", "warrior": "Warrior", "rogue": "Rogue", "warlock": "Warlock",
            "druid": "Druid", "priest": "Priest", "shaman": "Shaman", "paladin": "Paladin"}
SPEC_FIELD = {"mage/dps": "mage", "warrior/dps": "dpsWarrior", "rogue/dps": "rogue", "druid/feralcat": "feralCatDruid"}


def ret_simple(base, player):
    """Retribution's default is a "simple" rotation: WoWSims' page turns it into its Default APL with
    the picked aura and judgement written in (ui/specs/paladin/retribution/spec.ts simpleRotation).
    This does the same for the settings the default build has; a Holy Shock or Seal of Fury twist
    build would need the other two APL files."""
    simple = json.loads(player["rotation"].get("simple", {}).get("specRotationJson") or "{}")
    aura = {"RetributionAura": {"spellId": 10301, "rank": 5}, "DevotionAura": {"spellId": 10293, "rank": 7},
            "ConcentrationAura": {"spellId": 19746}}.get(simple.get("aura"))
    judge = {"JudgementOfTheCrusader": {"spellId": 20308, "rank": 6}, "JudgementOfLight": {"spellId": 20349, "rank": 4},
             "JudgementOfWisdom": {"spellId": 20357, "rank": 3}}.get(simple.get("assignedJudgement"))
    rot = siml(base + "/apls/default.apl.siml")
    values = {"Has assigned judgement": "true" if judge else "false",
              "Max Seal of Command Stacks": str(min(3, simple.get("uwSocStacks") or 3)),
              "Max Seal of Righteousness Stacks": str(min(3, simple.get("uwSorStacks") or 1)),
              "Pull range": str(max(11, simple.get("pullRange") or 25)),
              "Delay Major CDs": "%ss" % (simple.get("delayMajorCds") or 0)}
    for v in rot.get("valueVariables", []):
        if v["name"] in values:
            v["value"] = {"const": {"val": values[v["name"]]}}
    for g in rot.get("groups", []):
        if g["name"] == "Activate assigned aura" and aura:
            g["actions"] = [{"action": {"castSpell": {"spellId": aura}}}]
        if g["name"] == "Cast assigned judgement" and judge:
            g["actions"] = [{"action": {"castSpell": {"spellId": judge}}}]
    return {"type": "TypeAPL", "prepullActions": rot.get("prepullActions", []), "priorityList": rot.get("priorityList", []),
            "groups": rot.get("groups", []), "valueVariables": rot.get("valueVariables", [])}


def _talents(t):
    """A preset's talents: WoWSims wrote {"talentsString": "..."} until 2026-12-28 and a plain string since."""
    return t["talentsString"] if isinstance(t, dict) else t


def standard(build):
    """WoWSims' own request for one of the addon's builds."""
    kind, folder, name = BUILDS[build][:3]
    apl = BUILDS[build][3] if len(BUILDS[build]) > 3 else None
    base = WS + "/ui/specs/" + folder
    if kind == "siml":
        d = siml(base + "/defaults.siml")
        b = siml("%s/builds/%s.siml" % (base, name)) if name else None
        req = compose(d, b)
        pl = req["raid"]["parties"][0]["players"][0]
        if folder == "paladin/retribution" and (pl.get("rotation") or {}).get("type") == "TypeSimple":
            pl["rotation"] = ret_simple(base, pl)
    elif kind == "json":
        b = json.load(open("%s/builds/%s.build.json" % (base, name)))
        req = {"raid": {"parties": [{"players": [b["player"]], "buffs": b.get("partyBuffs", {})}],
                        "buffs": b.get("raidBuffs", {}), "debuffs": b.get("debuffs", {})},
               "encounter": b.get("encounter") or default_encounter()}
    else:
        tag = folder.replace("/", "_")
        cfg = json.load(open("%s/spec_%s.json" % (DUMPS, tag)))["CONFIG"]
        pre = json.load(open("%s/%s.json" % (DUMPS, tag)))
        cls = folder.split("/")[0]
        p = {"class": "Class" + CLASS_OF[cls], "race": "RaceOrc", "equipment": cfg["gear"],
             "consumables": cfg.get("consumables", {}), "buffs": cfg.get("individualBuffs", {}),
             "talentsString": _talents(cfg["talents"]), SPEC_FIELD[folder]: {"options": cfg.get("specOptions", {})}}
        _other(p, cfg.get("other", {}))
        raid, party, debuffs = cfg.get("raidBuffs", {}), cfg.get("partyBuffs", {}), cfg.get("debuffs", {})
        if name:
            b = pre[name]
            if b.get("gear"): p["equipment"] = b["gear"]["gear"]
            if b.get("talents"): p["talentsString"] = _talents(b["talents"].get("data", b["talents"]) if isinstance(b["talents"], dict) else b["talents"])
            rot = b.get("rotation") or {}
            if rot.get("kind") == "apl": p["rotation"] = rot["rotation"]
            s = b.get("settings") or {}
            if s.get("consumables"): p["consumables"] = s["consumables"]
            if s.get("buffs"): p["buffs"] = s["buffs"]
            if s.get("specOptions"): p[SPEC_FIELD[folder]] = {"options": s["specOptions"]}
            _other(p, s.get("playerOptions", {}))
            raid, party, debuffs = s.get("raidBuffs", raid), s.get("partyBuffs", party), s.get("debuffs", debuffs)
        # a spec whose default is a "simple" rotation (a few tick boxes) has a full priority list too:
        # the same list goes to both engines
        if apl and "rotation" not in p:
            p["rotation"] = pre[apl]["rotation"]
        req = {"raid": {"parties": [{"players": [p], "buffs": party}], "buffs": raid, "debuffs": debuffs},
               "encounter": default_encounter()}
    return req
