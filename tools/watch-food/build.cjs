// Erzeugt foods.json für die Apple-Watch-App aus den Daten und Regeln der Webseite.
// Aufruf: node tools/watch-food/build.cjs <Pfad zum Repo drmuskelcoach>
const fs = require('fs'), path = require('path');
const web = process.argv[2]; if (!web) { console.error('Pfad zum Webseiten-Repo fehlt'); process.exit(1); }
const X = require('./engine.cjs')(web), r1 = (v) => (v == null ? 0 : Math.round(v * 10) / 10);
const cols = ['id', 'n', 'en', 'src', 'cat', 'unit', 'brand', 'kcal', 'p', 'c', 'f', 'tok', 'cnt', 'first', 'nn', 'brandTok', 'portions'];
// Reihenfolge wie beim ersten Laden: türkische Namen hängen BLS-Einträge sonst ans Ende und ändern Gleichstände
const bls = new Map(JSON.parse(fs.readFileSync(path.join(web, 'lebensmittel-bls.json'), 'utf8')).rows.map((r, i) => ['bls:' + r[0], i]));
const list = X.foods.map((f, i) => [bls.has(f.id) ? bls.get(f.id) : 1e6 + i, f]).sort((a, b) => a[0] - b[0]).map((x) => x[1]);
// Allgemeine Wörter, bei denen die Suche sonst ein Gericht oder Restaurantprodukt vorn hätte
const prefer = {};
for (const [say, take] of [['kaese', 'Gouda'], ['cheese', 'Gouda'], ['hackfleisch', 'gemischtes Hackfleisch'], ['hack', 'gemischtes Hackfleisch'],
  ['salat', 'Kopfsalat roh'], ['salad', 'Kopfsalat roh'], ['pute', 'Putenbrust'], ['turkey', 'Putenbrust'], ['haehnchen', 'Hähnchenbrust'],
  ['chicken', 'Hähnchenbrust'], ['reis roh', 'Reis roh'], ['mandel', 'Mandel süß']]) {
  const f = X.api.search(take, { limit: 1 })[0]; if (!f) throw new Error('prefer: ' + take); prefer[say] = f.id; console.log(say, '→', f.n); }
// Shake-Pulver klar benennen, sonst trägt man das fertige Getränk als Pulver ein
const powder = (f) => (f.src === 'off' && f.kcal > 250 && /shake|whey|drink/i.test(f.n) && !/pulver|powder|riegel|bar\b/i.test(f.n) ? ', Pulver' : '');
const rows = list.map((f) => [f.id, f.n + powder(f), f.en || '', f.src, f.cat || '', f.unit || 'g', f.brand || '',
  r1(f.kcal != null ? f.kcal : f.kj != null ? f.kj / 4.184 : 0), r1(f.p), r1(f.c), r1(f.f),
  f._t.join(' '), f._n, f._first, f._nn, (f._a.concat(f._b)).join(' '),
  X.api.portionsFor(f).map((p) => [p.key, p.g, p.label])]);
const syn = X.SYN.map(([re, rep]) => [re.source, rep]);
const out = { source: 'BLS 4.0 (Max Rubner-Institut 2025); Restaurantangaben; eigene Schätzrezepte', cols, syn, prefer,
  stop: [...X.STOP], num: X.NUMW, states: X.STATE_WORDS, unitRe: X.UNIT_RE, filler: X.FILLER.source, generic: X.GENERIC_UNIT, rows };
const dst = path.join(__dirname, '../../scripts/watch/DrMuskelWatch/foods.json');
fs.writeFileSync(dst, JSON.stringify(out)); console.log(rows.length, 'Lebensmittel,', Math.round(fs.statSync(dst).size / 1024), 'KB');
