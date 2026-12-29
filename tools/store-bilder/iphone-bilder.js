// App-Store-Bilder mit iPhone-Ansichten (1290 × 2796): 01 Start, 08 Calisthenics, 09 Zu Hause, 10 Fortschritt.
// Die Ansichten kommen frisch aus der Web-App (Ordner in WEB, sonst /home/user/drmuskelcoach) mit Beispieldaten, das Logo also auch.
// Aufruf: node iphone-bilder.js <Zielordner> [de,en,es,tr,fr,it,pl,ru] [01,08,09,10,sprachen]   → <Ziel>/de-DE/iphone69_01.png …
// „sprachen“ = Bild mit den Flaggen aller Sprachen: Nummer 04 bei Deutsch und Englisch, sonst 02
// Deutsch und Englisch als PNG, die übrigen Sprachen als JPG (spart Platz im Repository)
const { chromium } = require('playwright'), http = require('http'), fs = require('fs'), path = require('path'), { execFileSync } = require('child_process');
const WEB = process.env.WEB || '/home/user/drmuskelcoach', ZIEL = process.argv[2];
const SPRACHEN = (process.argv[3] || 'de,en').split(','), NUR = (process.argv[4] || '01,08,09,10').split(',');
if (!ZIEL) throw Error('Zielordner fehlt');
const TYP = { '.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json', '.css': 'text/css', '.jpg': 'image/jpeg', '.webp': 'image/webp', '.png': 'image/png', '.woff': 'font/woff', '.woff2': 'font/woff2' };
const uri = f => `data:${TYP[path.extname(f)]};base64,` + fs.readFileSync(f).toString('base64');

const srv = http.createServer((q, a) => {
  const f = path.join(WEB, decodeURIComponent(q.url.split('?')[0]));
  if (!f.startsWith(WEB) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) { a.writeHead(404); return a.end(); }
  a.writeHead(200, { 'content-type': TYP[path.extname(f)] || 'application/octet-stream' }); a.end(fs.readFileSync(f));
}).listen(0);

const JETZT = new Date('2026-12-18T09:41:00+01:00');
// Beispieldaten: Profil „Alex“, 24 Trainings, zuletzt Rekord bei der Kniebeuge (90 kg × 8, steht auch auf dem Bild)
const daten = lg => {
  const z = n => String(n).padStart(2, '0'), L = [];
  localStorage.setItem('mc_lang', lg); localStorage.setItem('mc_ios_app', '1');
  localStorage.setItem('mc_prof', JSON.stringify({ name: 'Alex', sex: 'm', age: '29', h: '180', w: '82', act: '1.55', goal: 'aufbau', tempo: '0.5', zw: '', steps: '', job: 'sitz', gym: '' }));
  localStorage.setItem('mc_wn_n', JSON.stringify({ v: '1.5', n: 9 }));
  window.Capacitor = { isNativePlatform: () => true, getPlatform: () => 'ios', isPluginAvailable: () => true, Plugins: {} };
  // je Tag zwei Übungen: Startgewicht und Steigerung pro Woche
  const T = [[['bankdruecken', 55, 2.5], ['schulterpresse-maschine', 40, 0]], [['kniebeuge', 72.5, 2.5], ['beinpresse', 120, 4]], [['latzug', 50, 2.5], ['kh-rudern', 24, 0]]];
  for (let k = 24; k > 0; k--) {
    const d = new Date('2026-12-18T18:00:00'); d.setDate(d.getDate() - Math.round(k * 7 / 3) + 1);
    const i = (24 - k) % 3, w = Math.floor((24 - k) / 3), t = T[i], s = {};
    for (const [id, kg, plus] of t) s[id] = [0, 1, 2, 3].map(() => ({ kg: String(kg + w * plus), reps: id === 'kniebeuge' ? '8' : '10' }));
    L.push({ date: `${d.getFullYear()}-${z(d.getMonth() + 1)}-${z(d.getDate())}`, day: i, name: ['Push', lg === 'de' ? 'Beine' : 'Legs', 'Pull'][i], groups: [['brust'], ['beine'], ['ruecken']][i], kcal: 380, mins: 62,
      vol: Object.values(s).flat().reduce((a, q) => a + q.kg * q.reps, 0), sets: s, holds: [], bodyWeightKg: 82, ts: +d });
  }
  localStorage.setItem('mc_log', JSON.stringify(L));
};

const BILDER = {
  '01': { oeffnen: () => scrollTo(0, 0), breite: 730, links: 280, oben: 826, dreh: 0,
    marke: ['Gym · Calisthenics · Zuhause', 'Gym · Calisthenics · Home'], titel: [['Dein Coach', 'für jedes Training'], ['Your coach', 'for every workout']],
    text: ['Videos, Trainingsplan, Ernährung<br>und KI-Coach – alles in einer App', 'Videos, workout plan, nutrition<br>and AI coach – all in one app'],
    fotos: [['bankdruecken', ['Bankdrücken', 'Bench press'], -90, 1130, 420, -9, 1.5], ['kh-curls', ['Curls', 'Curls'], 900, 1105, 420, 9, 2, 'w/']],
    knoepfe: [[70, 2430, 1, '🎬', ['160+ Übungen als Video', '160+ exercises on video']], [830, 2430, 2, '🤖', ['KI-Coach', 'AI coach']], [70, 2586, 0, '🤸', ['Calisthenics', 'Calisthenics']], [500, 2586, 0, '💊', ['Supplements', 'Supplements']], [930, 2586, 0, '🏃', ['GPS', 'GPS']]] },
  '08': { oeffnen: () => openCaliEx(), breite: 770, links: 500, oben: 950, dreh: 5,
    marke: ['Neu', 'New'], titel: [['Vom Liegestütz', 'zum Front Lever'], ['From push-ups', 'to front lever']],
    text: ['45 Calisthenics-Übungen mit Video –<br>plus fertiger 3-Tage-Plan', '45 calisthenics exercises on video –<br>plus a ready-made 3-day plan'],
    fotos: [['human-flag', ['Human Flag', 'Human Flag'], 10, 990, 560, -5, 1]],
    knoepfe: [[60, 2290, 0, '💪', ['Muscle-up', 'Muscle-up']], [60, 2440, 0, '🤸', ['Handstand', 'Handstand']], [60, 2590, 1, '🔥', ['Front Lever', 'Front Lever']]] },
  '09': { oeffnen: () => openHomeEx(), breite: 790, links: 90, oben: 850, dreh: -4,
    titel: [['Training zu Hause', 'ohne Geräte'], ['Work out at home', 'no equipment']],
    text: ['27 Übungen mit Video und ein fertiger Plan –<br>nur Matte und Stuhl nötig', '27 exercises on video and a ready-made plan –<br>just a mat and a chair'],
    fotos: [['ausfallschritte', ['Ausfallschritte', 'Lunges'], 862, 1250, 420, 8, 2, 'w/']],
    knoepfe: [[219, 2580, 1, '🏠', ['Nur Matte und Stuhl', 'Just a mat and a chair']]] },
  '10': { oeffnen: () => setView('prog'), breite: 860, links: 215, oben: 850, dreh: 0,
    titel: [['Sieh, wie du', 'stärker wirst'], ['See how you get', 'stronger']],
    text: ['Rekorde, Trainingsvolumen, Kalender<br>und Wochen-Serie auf einen Blick', 'Records, training volume, calendar<br>and weekly streak at a glance'],
    fotos: [], knoepfe: [], rekord: ['🏆 Neuer Rekord', '🏆 New record', 'Kniebeuge', 'Squat', '90 kg × 8'] },
};

const ORDNER = { de: 'de-DE', en: 'en-US', es: 'es-ES', tr: 'tr', fr: 'fr-FR', it: 'it', pl: 'pl', ru: 'ru' };
// Übersetzungen der Werbetexte, Schlüssel ist der englische Text
const EN = ['Gym · Calisthenics · Home', 'Your coach', 'for every workout', 'Videos, workout plan, nutrition<br>and AI coach – all in one app', 'Bench press', 'Curls', '160+ exercises on video', 'AI coach', 'Calisthenics', 'Supplements',
  'New', 'From push-ups', 'to front lever', '45 calisthenics exercises on video –<br>plus a ready-made 3-day plan', 'Handstand',
  'Work out at home', 'no equipment', '27 exercises on video and a ready-made plan –<br>just a mat and a chair', 'Lunges', 'Just a mat and a chair',
  'See how you get', 'stronger', 'Records, training volume, calendar<br>and weekly streak at a glance', '🏆 New record', 'Squat', '90 kg × 8'];
const UE = {
  es: ['Gym · Calistenia · Casa', 'Tu coach', 'para cada entreno', 'Vídeos, plan de entrenamiento, nutrición<br>y coach con IA, todo en una app', 'Press banca', 'Curl', '160+ ejercicios en vídeo', 'Coach con IA', 'Calistenia', 'Suplementos',
    'Nuevo', 'De las flexiones', 'al front lever', '45 ejercicios de calistenia en vídeo<br>y un plan listo de 3 días', 'Pino',
    'Entrena en casa', 'sin equipo', '27 ejercicios en vídeo y un plan listo:<br>solo una esterilla y una silla', 'Zancadas', 'Solo esterilla y silla',
    'Mira cómo te', 'haces más fuerte', 'Récords, volumen, calendario<br>y racha semanal de un vistazo', '🏆 Nuevo récord', 'Sentadilla', '90 kg × 8'],
  tr: ['Salon · Kalistenik · Ev', 'Koçun', 'her antrenmanda', 'Videolar, antrenman planı, beslenme<br>ve yapay zekâ koçu tek uygulamada', 'Bench press', 'Curl', '160+ videolu egzersiz', 'Yapay zekâ koçu', 'Kalistenik', 'Takviyeler',
    'Yeni', 'Şınavdan', 'front lever’a', '45 videolu kalistenik egzersizi<br>ve hazır 3 günlük plan', 'Amuda kalkma',
    'Evde antrenman', 'ekipmansız', '27 videolu egzersiz ve hazır bir plan:<br>bir mat ve bir sandalye yeter', 'Lunge', 'Bir mat, bir sandalye',
    'Her hafta', 'daha güçlü', 'Rekorlar, antrenman hacmi, takvim<br>ve haftalık seri tek bakışta', '🏆 Yeni rekor', 'Squat', '90 kg × 8'],
  fr: ['Salle · Callisthénie · Maison', 'Ton coach', 'à chaque séance', 'Vidéos, programme, nutrition<br>et coach IA dans une seule app', 'Développé', 'Curls', '160+ exercices en vidéo', 'Coach IA', 'Callisthénie', 'Compléments',
    'Nouveau', 'Des pompes', 'au front lever', '45 exercices de callisthénie en vidéo<br>et un programme prêt de 3 jours', 'Équilibre',
    'À la maison', 'sans matériel', '27 exercices en vidéo et un programme prêt :<br>un tapis et une chaise suffisent', 'Fentes', 'Un tapis et une chaise',
    'Regarde-toi', 'progresser', 'Records, volume, calendrier<br>et série de semaines en un coup d’œil', '🏆 Nouveau record', 'Squat', '90 kg × 8'],
  it: ['Palestra · Calisthenics · Casa', 'Il tuo coach', 'per ogni workout', 'Video, scheda, alimentazione<br>e coach IA in un’unica app', 'Panca piana', 'Curl', '160+ esercizi in video', 'Coach IA', 'Calisthenics', 'Integratori',
    'Novità', 'Dai piegamenti', 'al front lever', '45 esercizi di calisthenics in video<br>e una scheda pronta di 3 giorni', 'Verticale',
    'Allenati a casa', 'senza attrezzi', '27 esercizi in video e una scheda pronta:<br>bastano un tappetino e una sedia', 'Affondi', 'Tappetino e sedia',
    'Guarda come', 'diventi più forte', 'Record, volume, calendario<br>e serie settimanale a colpo d’occhio', '🏆 Nuovo record', 'Squat', '90 kg × 8'],
  pl: ['Siłownia · Kalistenika · Dom', 'Twój trener', 'na każdy trening', 'Wideo, plan treningowy, odżywianie<br>i trener AI w jednej aplikacji', 'Wyciskanie', 'Uginanie', '160+ ćwiczeń na wideo', 'Trener AI', 'Kalistenika', 'Suplementy',
    'Nowość', 'Od pompek', 'po front lever', '45 ćwiczeń kalistenicznych na wideo<br>i gotowy plan na 3 dni', 'Stanie na rękach',
    'Trening w domu', 'bez sprzętu', '27 ćwiczeń na wideo i gotowy plan:<br>wystarczą mata i krzesło', 'Wykroki', 'Tylko mata i krzesło',
    'Zobacz, jak', 'rośnie Twoja siła', 'Rekordy, objętość, kalendarz<br>i seria tygodni w jednym miejscu', '🏆 Nowy rekord', 'Przysiad', '90 kg × 8'],
  ru: ['Зал · Калистеника · Дом', 'Твой тренер', 'на каждый день', 'Видео, план тренировок, питание<br>и ИИ-тренер в одном приложении', 'Жим лёжа', 'Бицепс', '160+ упражнений на видео', 'ИИ-тренер', 'Калистеника', 'Добавки',
    'Новинка', 'От отжиманий', 'до front lever', '45 упражнений калистеники на видео<br>и готовый план на 3 дня', 'Стойка на руках',
    'Тренировки дома', 'без инвентаря', '27 упражнений на видео и готовый план:<br>нужны только коврик и стул', 'Выпады', 'Только коврик и стул',
    'Смотри, как ты', 'становишься сильнее', 'Рекорды, объём, календарь<br>и серия недель на одном экране', '🏆 Новый рекорд', 'Приседания', '90 кг × 8'],
};
// Flaggenbild: Überschrift (2 Zeilen), Text, „Neu“
const FLAGGEN = [['🇩🇪🇦🇹', 'Deutsch'], ['🇬🇧', 'English'], ['🇪🇸', 'Español'], ['🇹🇷', 'Türkçe'], ['🇫🇷', 'Français'], ['🇮🇹', 'Italiano'], ['🇵🇱', 'Polski'], ['🇷🇺', 'Русский']];
const SPR = {
  de: ['Jetzt in', '8 Sprachen', 'Auch dein KI-Coach antwortet<br>in deiner Sprache', 'Neu'],
  en: ['Now in', '8 languages', 'Your AI coach answers<br>in your language too', 'New'],
  es: ['Ahora en', '8 idiomas', 'Tu coach con IA también<br>responde en tu idioma', 'Nuevo'],
  tr: ['Şimdi', '8 dilde', 'Yapay zekâ koçun da<br>senin dilinde yanıt verir', 'Yeni'],
  fr: ['Désormais en', '8 langues', 'Ton coach IA te répond<br>aussi dans ta langue', 'Nouveau'],
  it: ['Ora in', '8 lingue', 'Anche il coach IA risponde<br>nella tua lingua', 'Novità'],
  pl: ['Teraz w', '8 językach', 'Trener AI też odpowiada<br>w Twoim języku', 'Nowość'],
  ru: ['Теперь на', '8 языках', 'ИИ-тренер тоже отвечает<br>на твоём языке', 'Новинка'],
};
for (const l in UE) if (UE[l].length !== EN.length) throw Error(`${l}: ${UE[l].length} statt ${EN.length} Texte`);

const ansicht = async (b, lg, oeffnen) => {
  const ctx = await b.newContext({ viewport: { width: 440, height: 880 }, deviceScaleFactor: 3, isMobile: true, hasTouch: true, serviceWorkers: 'block', locale: ORDNER[lg].length > 2 ? ORDNER[lg] : lg, timezoneId: 'Europe/Berlin' });
  await ctx.route(u => u.hostname !== 'localhost', r => r.abort()); await ctx.addInitScript(daten, lg);
  const p = await ctx.newPage(); p.on('pageerror', e => console.log(lg, 'Fehler in der App:', e.message));
  await p.clock.install({ time: JETZT }); await p.goto(`http://localhost:${srv.address().port}/index.html?app=ios`, { waitUntil: 'domcontentloaded' });
  await p.addStyleTag({ content: '#onb,#wnPop,.toast2,#regWall,#gate,#instCard,#nagBak{display:none!important}::-webkit-scrollbar{display:none}' });
  await p.waitForTimeout(3000); await p.evaluate(oeffnen); await p.waitForTimeout(2500); await p.evaluate(() => scrollTo(0, 0)); await p.waitForTimeout(500);
  const s = 'data:image/png;base64,' + (await p.screenshot()).toString('base64'); await ctx.close(); return s;
};

const seite = (c, i, bild, u, lg) => `<!doctype html><html lang=${lg}><meta charset=utf-8><style>
@font-face{font-family:Osw;src:url(${uri(WEB + '/fonts/oswald-cyr.woff2')});font-weight:200 700;unicode-range:U+0301,U+0400-045F}
@font-face{font-family:Osw;src:url(${uri(WEB + '/fonts/oswald.woff')});font-weight:200 700}
*{box-sizing:border-box;margin:0}body{width:1290px;height:2796px;overflow:hidden;position:relative;color:#fff;font-family:Inter,sans-serif;background:radial-gradient(900px 760px at 50% 24%,#34420f 0,#1a230d 48%,#0a0d0a 100%)}
#kopf{position:absolute;left:0;right:0;top:${c.marke ? 116 : 130}px;text-align:center}
#marke{display:inline-block;background:#c8f535;color:#0b0f14;border-radius:40px;padding:0 26px;font:600 33px/62px Inter;letter-spacing:4px;text-transform:uppercase;margin-bottom:14px}
h1,h2{font:700 168px/1.2 Osw;text-transform:uppercase;white-space:nowrap}h2{color:#c8f535;text-shadow:0 0 60px #c8f53566;margin-top:-6px}
#kopf p{font:500 47px/1.34 Inter;color:#dfe5d8;margin-top:26px;white-space:nowrap}
.handy{position:absolute;left:${c.links}px;top:${c.oben}px;width:${c.breite}px;transform:rotate(${c.dreh}deg)}
.handy>div{width:462px;transform-origin:0 0;transform:scale(${c.breite / 462});border:11px solid #1d231c;outline:1.5px solid #4a5447;outline-offset:-1px;border-radius:62px;background:#0b0f0c;overflow:hidden;padding-bottom:14px;box-shadow:0 30px 80px #000a}
.leiste{height:62px;display:flex;justify-content:space-between;align-items:center;padding:4px 34px 0 42px;font:600 17px Inter;position:relative}.leiste i{position:absolute;left:50%;top:12px;width:118px;height:33px;border-radius:20px;background:#000;transform:translateX(-50%)}
.handy img{display:block;width:440px}
.foto{position:absolute;border:3px solid #9fc22c;border-radius:56px;overflow:hidden;box-shadow:0 20px 60px #000a}.foto img{display:block;width:100%;height:100%;object-fit:cover}
.foto b,.k{border:2px solid #6d8423;background:#11160ff2;border-radius:60px;white-space:nowrap}.foto b{position:absolute;bottom:36px;font:600 34px/66px Inter;padding:0 22px}
.k{position:absolute;font:600 42px/94px Inter;padding:0 38px}.k.a{background:#c8f535;color:#0b0f14;border:0;font:600 50px/124px Osw;padding:0 44px;box-shadow:0 0 60px #c8f53555}.k.g{font:600 50px/122px Osw;padding:0 42px}
#rekord{position:absolute;left:680px;top:2150px;width:580px;transform:rotate(4deg);background:#151a13f5;border:2px solid #5d6f24;border-radius:44px;padding:34px 40px;box-shadow:0 24px 70px #000c}#rekord small{display:block;font:600 32px Inter;letter-spacing:3px;color:#aab3a2;text-transform:uppercase}#rekord b{display:block;font:600 66px/1.25 Osw;margin-top:8px}#rekord b+b{color:#c8f535;font-size:80px;margin:0}
</style><div id=kopf>${c.marke ? `<span id=marke>${u(c.marke[i])}</span>` : ''}<h1>${u(c.titel[i][0])}</h1><h2>${u(c.titel[i][1])}</h2><p>${u(c.text[i])}</p></div>
${c.fotos.map(([v, n, l, o, w, d, t, f]) => `<div class=foto style="left:${l}px;top:${o}px;width:${w}px;height:${Math.round(w * 1.9)}px;transform:rotate(${d}deg)"><img src="${foto(v, t, f)}"><b style="${l < 300 ? 'left:36px' : 'right:22px'}">▶ ${u(n[i])}</b></div>`).join('')}
<div class=handy><div><div class=leiste><span>9:41</span><i></i><svg width=70 height=16 viewBox="0 0 70 16" fill=#fff><rect x=0 y=10 width=3.4 height=5 rx=1 /><rect x=5 y=7 width=3.4 height=8 rx=1 /><rect x=10 y=4 width=3.4 height=11 rx=1 /><rect x=15 y=1 width=3.4 height=14 rx=1 /><path d="M31 2.6c3 0 5.800 1.200 7.900 3.200l-1.700 1.800A9 9 0 0 0 31 5.100a9 9 0 0 0-6.200 2.500l-1.700-1.800A11.400 11.400 0 0 1 31 2.600zm0 4.500c1.800 0 3.500.700 4.700 1.900L34 10.800a4.300 4.300 0 0 0-6 0L26.300 9A6.800 6.800 0 0 1 31 7.100zm0 4.400c.7 0 1.300.300 1.800.700L31 14.100l-1.800-1.900c.5-.4 1.100-.7 1.800-.7z"/><rect x=44 y=2 width=21 height=12 rx=3.5 fill=none stroke=#fff stroke-opacity=.5 /><rect x=46 y=4 width=17 height=8 rx=2 /><rect x=66.500 y=6 width=1.800 height=4 rx=.9 opacity=.6 /></svg></div><img src="${bild}"></div></div>
${c.knoepfe.map(([l, o, s, e, t]) => `<div class="k ${['', 'a', 'g'][s]}" style="left:${l}px;top:${o}px">${e} ${u(t[i])}</div>`).join('')}
${c.rekord ? `<div id=rekord><small>${u(c.rekord[i])}</small><b>${u(c.rekord[2 + i])}</b><b>${u(c.rekord[4])}</b></div>` : ''}`;
// Grundgerüst von seite() ohne Handy, dazu Flaggen und drei Handys in verschiedenen Sprachen (Mitte = eigene)
const flaggenSeite = (lg, [links, mitte, rechts]) => {
  const [t1, t2, text, neu] = SPR[lg], c = { marke: [neu], titel: [[t1, t2]], text: [text], fotos: [], knoepfe: [], breite: 660, links: 315, oben: 1500, dreh: 0 };
  const handy = (bild, l, o, d) => seite(c, 0, bild, x => x, lg).match(/<div class=handy>[\s\S]*$/)[0].replace('class=handy', `class="handy${d ? ' s' : ''}" style="left:${l}px;top:${o}px;transform:rotate(${d}deg)"`);
  return seite(c, 0, '', x => x, lg).replace(/<div class=handy>[\s\S]*$/, '') + `<style>
#fl{position:absolute;left:75px;top:800px;width:1140px;display:grid;grid-template-columns:1fr 1fr;gap:26px 28px}
#fl div{display:flex;align-items:center;gap:26px;height:134px;padding:0 34px;border:3px solid #6d8423;border-radius:40px;background:#11160ff2;font:600 56px Inter}#fl div.ich{background:#c8f535;color:#0b0f14;border-color:#c8f535;box-shadow:0 0 60px #c8f53555}#fl i{white-space:nowrap;letter-spacing:6px;font:normal 84px/1 'Noto Color Emoji'}
.handy.s{opacity:.8}</style>` + handy(links, -120, 1640, -7) + handy(rechts, 750, 1640, 7) + handy(mitte, 315, 1500, 0)
    + `<div id=fl>${FLAGGEN.map(([f, n]) => `<div${n === FLAGGEN[Object.keys(ORDNER).indexOf(lg)][1] ? ' class=ich' : ''}><i>${f}</i>${n}</div>`).join('')}</div>`;
};
// Standbild aus dem Übungsvideo bei Sekunde t; ordner 'w/' = Athletin
const foto = (v, t, ordner = '') => 'data:image/jpeg;base64,' + execFileSync('ffmpeg', ['-v', 'error', '-ss', String(t), '-i', `${WEB}/videos/${ordner}${v}.mp4`, '-frames:v', '1', '-q:v', '2', '-f', 'mjpeg', '-'], { maxBuffer: 2e7 }).toString('base64');

(async () => {
  const b = await chromium.launch();
  await Promise.all(SPRACHEN.flatMap(lg => NUR.map(async n => {
    const c = BILDER[n], i = lg === 'de' ? 0 : 1, u = s => UE[lg]?.[EN.indexOf(s)] || s, ordner = path.join(ZIEL, ORDNER[lg]), nr = n !== 'sprachen' ? n : UE[lg] ? '02' : '04'; fs.mkdirSync(ordner, { recursive: true });
    const p = await b.newPage({ viewport: { width: 1290, height: 2796 } });
    if (n === 'sprachen') {
      const [l, r] = ['es', 'tr', 'fr'].filter(x => x !== lg);
      await p.setContent(flaggenSeite(lg, await Promise.all([l, lg, r].map(x => ansicht(b, x, BILDER['01'].oeffnen)))));
    } else await p.setContent(seite(c, i, await ansicht(b, lg, c.oeffnen), u, lg)); await p.evaluate(() => document.fonts.ready);
    // Überschrift auf die Bildbreite begrenzen
    await p.evaluate(() => { for (const h of document.querySelectorAll('h1,h2')) { h.style.display = 'inline-block'; const w = h.offsetWidth; h.style.display = ''; if (w > 1150) h.style.fontSize = 168 * 1150 / w + 'px'; } });
    // Übersetzte Knöpfe sind verschieden lang: Reihen neu zentrieren, bei Bedarf verkleinern (08 bleibt linksbündig)
    if (UE[lg]) await p.evaluate(mitte => {
      const reihen = {}; for (const k of document.querySelectorAll('.k')) (reihen[k.style.top] ||= []).push(k);
      if (mitte) for (const r of Object.values(reihen)) {
        const breite = () => r.reduce((a, k) => a + k.offsetWidth, 24 * (r.length - 1));
        for (let z = 1; breite() > 1190 && z < 25; z++) for (const k of r) { k.style.fontSize = parseFloat(getComputedStyle(k).fontSize) - 1 + 'px'; k.style.paddingInline = '30px'; }
        let x = (1290 - breite()) / 2; for (const k of r) { k.style.left = x + 'px'; x += k.offsetWidth + 24; }
      }
      const t = document.querySelector('#kopf p'); t.style.display = 'inline-block'; const w = t.offsetWidth; t.style.display = ''; if (w > 1190) t.style.fontSize = 47 * 1190 / w + 'px';
    }, n !== '08');
    await p.screenshot(UE[lg] ? { path: path.join(ordner, `iphone69_${nr}.jpg`), type: 'jpeg', quality: 90 } : { path: path.join(ordner, `iphone69_${nr}.png`) }); await p.close(); console.log(lg, n);
  })));
  await b.close(); srv.close();
})();
