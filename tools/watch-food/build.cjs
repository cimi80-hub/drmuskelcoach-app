// Erzeugt foods.json für die Apple-Watch-App aus den Daten und Regeln der Webseite.
// Aufruf: node tools/watch-food/build.cjs <Pfad zum Repo drmuskelcoach>
const fs = require('fs'), path = require('path');
const web = process.argv[2]; if (!web) { console.error('Pfad zum Webseiten-Repo fehlt'); process.exit(1); }
const X = require('./engine.cjs')(web), r1 = (v) => (v == null ? 0 : Math.round(v * 10) / 10);
const cols = ['id', 'n', 'en', 'src', 'cat', 'unit', 'brand', 'kcal', 'p', 'c', 'f', 'tok', 'cnt', 'first', 'nn', 'brandTok', 'portions'];
const rows = X.foods.map((f) => [f.id, f.n, f.en || '', f.src, f.cat || '', f.unit || 'g', f.brand || '',
  r1(f.kcal != null ? f.kcal : f.kj != null ? f.kj / 4.184 : 0), r1(f.p), r1(f.c), r1(f.f),
  f._t.join(' '), f._n, f._first, f._nn, (f._a.concat(f._b)).join(' '),
  X.api.portionsFor(f).map((p) => [p.key, p.g, p.label])]);
const syn = X.SYN.map(([re, rep]) => [re.source, rep]);
const out = { source: 'BLS 4.0 (Max Rubner-Institut 2025); Restaurantangaben; eigene Schätzrezepte', cols, syn,
  stop: [...X.STOP], num: X.NUMW, states: X.STATE_WORDS, unitRe: X.UNIT_RE, filler: X.FILLER.source, generic: X.GENERIC_UNIT, rows };
const dst = path.join(__dirname, '../../scripts/watch/DrMuskelWatch/foods.json');
fs.writeFileSync(dst, JSON.stringify(out)); console.log(rows.length, 'Lebensmittel,', Math.round(fs.statSync(dst).size / 1024), 'KB');
