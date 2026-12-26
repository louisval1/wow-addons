// Dump WoWSims' preset objects of one spec as JSON. Usage: node dump.js <path to presets.ts> <out.json>
const esbuild = require('esbuild'), path = require('path'), fs = require('fs'), cp = require('child_process'), Module = require('module');
const WS = process.env.WOWSIMS || '/root/ref/wowsims-forever';
const [src, out] = process.argv.slice(2);
const REAL = ['@features/settings/model/consumables_auto_gen'];
const plugin = { name: 'ws', setup(b) {
  b.onResolve({ filter: /^@/ }, a => REAL.includes(a.path)
    ? { path: path.join(WS, 'ui', a.path.slice(1).replace(/^features/, 'features')) + '.ts' }
    : { path: a.path, external: true });
  b.onResolve({ filter: /\.siml$/ }, a => ({ path: path.resolve(a.resolveDir, a.path), namespace: 'siml' }));
  b.onLoad({ filter: /.*/, namespace: 'siml' }, a => {
    const r = cp.spawnSync(WS + '/bin/wowsimcli', ['siml', 'parse', '-json', a.path], { encoding: 'utf8', maxBuffer: 1 << 26 });
    return { contents: 'module.exports = ' + (r.stdout && r.stdout.trim().startsWith('{') ? r.stdout : 'null') + ';', loader: 'js' };
  });
} };
let member;
const captured = [];
const keep = args => { for (const a of args) if (a && typeof a === 'object' && a.defaults) captured.push(a); };
const type = name => new Proxy(function () {}, {
  get(_, p) {
    if (p === 'create' || p === 'fromJson' || p === 'fromPartial') return x => x === undefined ? {} : x;
    if (p === 'fromJsonString') return s => JSON.parse(s);
    if (p === 'toJson') return x => x;
    if (p === 'clone') return x => JSON.parse(JSON.stringify(x));
    if (p === Symbol.toPrimitive || p === 'toString') return () => name;
    if (typeof p === 'symbol') return undefined;
    return member(String(p));
  },
  apply(_, __, args) { keep(args); return member(name + '()'); },
  construct() { return member(name + '()'); },
});
// an enum member, or a helper of a type that is called: read as its name, called as a record of the call
member = name => new Proxy(function () {}, {
  get(_, p) {
    if (p === 'toJSON' || p === 'toString' || p === 'valueOf' || p === Symbol.toPrimitive) return () => name;
    if (typeof p === 'symbol') return undefined;
    return member(name + '.' + String(p));
  },
  apply(_, __, args) { keep(args); return member(name + '()'); },
  construct() { return member(name + '()'); },
});
const stub = mod => Object.create(new Proxy({}, { get(_, p) {
  if (p === '__esModule') return true;
  if (typeof p === 'symbol') return undefined;
  if (mod === '@app/preset_utils') return (name, a, b) => {
    if (p === 'makePresetGear') return { kind: 'gear', name, gear: a, opts: b };
    if (p === 'makePresetAPLRotation') return { kind: 'apl', name, rotation: a, opts: b };
    if (p === 'makePresetTalents') return { kind: 'talents', name, data: a, opts: b };
    if (p === 'makePresetBuild' || p === 'makePresetBuildFromJSON') return { kind: 'build', name, ...(a || {}), extra: b };
    return { kind: String(p), name, a, b };
  };
  return type(String(p));
} }));
const load = Module._load;
Module._load = function (req, ...rest) { return req.startsWith('@') ? stub(req) : load.call(this, req, ...rest); };
const tmp = path.join(__dirname, 'bundle.' + process.pid + '.cjs');
esbuild.build({ entryPoints: [src], bundle: true, format: 'cjs', platform: 'node', outfile: tmp, plugins: [plugin], logLevel: 'error',
  loader: { '.json': 'json' }, tsconfigRaw: '{}', define: { 'import.meta.env': '{}' } }).then(() => {
  const m = require(tmp);
  fs.unlinkSync(tmp);
  const seen = new WeakSet();
  fs.writeFileSync(out, JSON.stringify(captured.length ? Object.assign({ CONFIG: captured[0].defaults }, m) : m, (k, v) => {
    if (typeof v === 'function') return undefined;
    if (typeof v === 'bigint') return Number(v);
    return v;
  }));
  console.log(Object.keys(m).join(' '));
}).catch(e => { console.error(String(e).slice(0, 2000)); process.exit(1); });
