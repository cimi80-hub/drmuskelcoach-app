// Lädt die echte food-engine.js der Webseite in Node (ohne Browser) und legt interne Teile offen.
const fs = require('fs'), path = require('path');
module.exports = function (web) {
  const J = (f) => JSON.parse(fs.readFileSync(path.join(web, f), 'utf8'));
  let src = fs.readFileSync(path.join(web, 'food-engine.js'), 'utf8');
  const mark = 'window.DMCFood = api;';
  if (!src.includes(mark)) throw new Error('food-engine.js: Einstiegspunkt nicht gefunden');
  src = src.replace(mark, 'window.X={api,foods,SYN,STOP,NUMW,STATE_WORDS,UNIT_RE,FILLER,GENERIC_UNIT,CAT_DEFAULT,loadBLS,loadEst,loadRest,loadTurkish,loadOFF};' + mark);
  const window = {};
  new Function('window', 'localStorage', src)(window, { getItem: () => null, setItem() {} });
  const X = window.X;
  X.loadBLS(J('lebensmittel-bls.json')); X.loadEst(J('gerichte-schaetzwerte.json'));
  X.loadRest(J('restaurants.json')); X.loadTurkish(J('foods_turkish.json'));
  // Von den 25.000 Markenprodukten nur Sportnahrung – der Rest wäre für die Uhr zu groß
  const off = J('off-de.json'), n = off.cols.indexOf('n');
  off.rows = off.rows.filter((r) => /\bwhey\b|protein[ -]?(shake|drink|riegel|bar|pudding|pulver|powder)/i.test(r[n]));
  X.loadOFF(off);
  return X;
};
