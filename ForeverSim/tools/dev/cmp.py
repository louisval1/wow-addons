"""WoWSims' preset through WoWSims, and its translation through the reference: per-spell casts and DPS."""
import sys, json, copy, os
os.environ.setdefault("ENGINE", os.path.expanduser("~/ref/mythicsim-forever-engine"))
os.environ.setdefault("WOWSIMS", os.path.expanduser("~/ref/wowsims-forever"))
os.environ.setdefault("WORK", "/tmp/fs-work")
os.environ.setdefault("DUMPS", os.path.join(os.path.dirname(os.path.abspath(__file__)), "dumps"))
sys.path.insert(0, 'tools')
import wowsims as w
N = int(os.environ.get('N', '300'))
NAMES = json.load(open(os.environ["WOWSIMS"] + '/sim/siml/names.json')) if os.path.exists(os.environ["WOWSIMS"] + '/sim/siml/names.json') else {}

def rows(pl, n, dur):
    out = {}
    def add(prefix, unit):
        for a in unit.get('actions', []):
            i = a['id']; key = prefix + str(i.get('spellId') or i.get('itemId') or i.get('otherId')) + (('/' + str(i['tag'])) if i.get('tag') else '')
            c = d = 0
            for t in a.get('targets', []):
                c += t.get('casts', 0); d += t.get('damage', 0)
            e = out.setdefault(key, [0, 0]); e[0] += c / n; e[1] += d / n / dur
    add('', pl)
    for q in pl.get('pets', []): add('pet:', q)
    return out

def main(b, verbose=True):
    std = json.load(open('tools/requests/base/%s.json' % b))
    ws = w.standard(b)
    if os.environ.get("RACE") == "base":   # the race the standard character keeps
        w.P(ws)["race"] = w.P(std)["race"]
    dur = ws['encounter']['duration']
    a = w.ws_run('cw_' + b, copy.deepcopy(ws), N)
    r, d, pl = w.translate(copy.deepcopy(ws), std, 'cr_' + b, N)
    stop = [x for x in d if x.startswith('STOP')]
    if not pl:
        print(b, 'WoWSims %.1f' % a['dps']['avg'], 'reference REFUSED', stop[0][-300:] if stop else d[-3:]); return
    A, B = rows(a, N, dur), rows(pl, N, dur)
    print('%s WoWSims %.1f reference %.1f (%+.1f%%)' % (b, a['dps']['avg'], pl['dps']['avg'], (pl['dps']['avg'] / a['dps']['avg'] - 1) * 100))
    if verbose:
        for k in sorted(set(A) | set(B), key=lambda k: -abs(A.get(k, [0, 0])[1] - B.get(k, [0, 0])[1]))[:int(os.environ.get('TOP', '14'))]:
            x, y = A.get(k, [0, 0]), B.get(k, [0, 0])
            print('   %-22s WS casts %6.1f dps %7.1f | REF casts %6.1f dps %7.1f | %+7.1f' % (k, x[0], x[1], y[0], y[1], y[1] - x[1]))
        print('   notes:', '; '.join(x for x in d if not x.startswith('STOP'))[:600])
    return r

if __name__ == '__main__':
    for b in sys.argv[1:]: main(b)
