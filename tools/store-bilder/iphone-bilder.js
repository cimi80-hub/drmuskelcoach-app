// App-Store-Bilder mit iPhone-Ansichten (1290 × 2796): 01 Start, 08 Calisthenics, 09 Zu Hause, 10 Fortschritt.
// Die Ansichten kommen frisch aus der Web-App (Ordner in WEB, sonst /home/user/drmuskelcoach) mit Beispieldaten, das Logo also auch.
// Aufruf: node iphone-bilder.js <Zielordner> [de,en] [01,08,09,10]   → <Ziel>/de-DE/iphone69_01.png …
const { chromium } = require('playwright'), http = require('http'), fs = require('fs'), path = require('path'), { execFileSync } = require('child_process');
const WEB = process.env.WEB || '/home/user/drmuskelcoach', ZIEL = process.argv[2];
const SPRACHEN = (process.argv[3] || 'de,en').split(','), NUR = (process.argv[4] || '01,08,09,10').split(',');
if (!ZIEL) throw Error('Zielordner fehlt');
const TYP = { '.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json', '.css': 'text/css', '.jpg': 'image/jpeg', '.webp': 'image/webp', '.png': 'image/png', '.woff': 'font/woff' };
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
    L.push({ date: `${d.getFullYear()}-${z(d.getMonth() + 1)}-${z(d.getDate())}`, day: i, name: ['Push', lg === 'en' ? 'Legs' : 'Beine', 'Pull'][i], groups: [['brust'], ['beine'], ['ruecken']][i], kcal: 380, mins: 62,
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

const ansicht = async (b, lg, oeffnen) => {
  const ctx = await b.newContext({ viewport: { width: 440, height: 880 }, deviceScaleFactor: 3, isMobile: true, hasTouch: true, serviceWorkers: 'block', locale: lg === 'en' ? 'en-US' : 'de-DE', timezoneId: 'Europe/Berlin' });
  await ctx.route(u => u.hostname !== 'localhost', r => r.abort()); await ctx.addInitScript(daten, lg);
  const p = await ctx.newPage(); p.on('pageerror', e => console.log(lg, 'Fehler in der App:', e.message));
  await p.clock.install({ time: JETZT }); await p.goto(`http://localhost:${srv.address().port}/index.html?app=ios`, { waitUntil: 'domcontentloaded' });
  await p.addStyleTag({ content: '#onb,#wnPop,.toast2,#regWall,#gate,#instCard,#nagBak{display:none!important}::-webkit-scrollbar{display:none}' });
  await p.waitForTimeout(3000); await p.evaluate(oeffnen); await p.waitForTimeout(2500); await p.evaluate(() => scrollTo(0, 0)); await p.waitForTimeout(500);
  const s = 'data:image/png;base64,' + (await p.screenshot()).toString('base64'); await ctx.close(); return s;
};

const seite = (c, i, bild) => `<meta charset=utf-8><style>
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
</style><div id=kopf>${c.marke ? `<span id=marke>${c.marke[i]}</span>` : ''}<h1>${c.titel[i][0]}</h1><h2>${c.titel[i][1]}</h2><p>${c.text[i]}</p></div>
${c.fotos.map(([v, n, l, o, w, d, t, f]) => `<div class=foto style="left:${l}px;top:${o}px;width:${w}px;height:${Math.round(w * 1.9)}px;transform:rotate(${d}deg)"><img src="${foto(v, t, f)}"><b style="${l < 300 ? 'left:36px' : 'right:22px'}">▶ ${n[i]}</b></div>`).join('')}
<div class=handy><div><div class=leiste><span>9:41</span><i></i><svg width=70 height=16 viewBox="0 0 70 16" fill=#fff><rect x=0 y=10 width=3.4 height=5 rx=1 /><rect x=5 y=7 width=3.4 height=8 rx=1 /><rect x=10 y=4 width=3.4 height=11 rx=1 /><rect x=15 y=1 width=3.4 height=14 rx=1 /><path d="M31 2.6c3 0 5.800 1.200 7.900 3.200l-1.700 1.800A9 9 0 0 0 31 5.100a9 9 0 0 0-6.200 2.500l-1.700-1.800A11.400 11.400 0 0 1 31 2.600zm0 4.500c1.800 0 3.500.700 4.700 1.900L34 10.800a4.300 4.300 0 0 0-6 0L26.300 9A6.800 6.800 0 0 1 31 7.100zm0 4.400c.7 0 1.300.300 1.800.700L31 14.100l-1.800-1.900c.5-.4 1.100-.7 1.800-.7z"/><rect x=44 y=2 width=21 height=12 rx=3.5 fill=none stroke=#fff stroke-opacity=.5 /><rect x=46 y=4 width=17 height=8 rx=2 /><rect x=66.500 y=6 width=1.800 height=4 rx=.9 opacity=.6 /></svg></div><img src="${bild}"></div></div>
${c.knoepfe.map(([l, o, s, e, t]) => `<div class="k ${['', 'a', 'g'][s]}" style="left:${l}px;top:${o}px">${e} ${t[i]}</div>`).join('')}
${c.rekord ? `<div id=rekord><small>${c.rekord[i]}</small><b>${c.rekord[2 + i]}</b><b>${c.rekord[4]}</b></div>` : ''}`;
// Standbild aus dem Übungsvideo bei Sekunde t; ordner 'w/' = Athletin
const foto = (v, t, ordner = '') => 'data:image/jpeg;base64,' + execFileSync('ffmpeg', ['-v', 'error', '-ss', String(t), '-i', `${WEB}/videos/${ordner}${v}.mp4`, '-frames:v', '1', '-q:v', '2', '-f', 'mjpeg', '-'], { maxBuffer: 2e7 }).toString('base64');

(async () => {
  const b = await chromium.launch();
  await Promise.all(SPRACHEN.flatMap(lg => NUR.map(async n => {
    const c = BILDER[n], i = lg === 'en' ? 1 : 0, ordner = path.join(ZIEL, i ? 'en-US' : 'de-DE'); fs.mkdirSync(ordner, { recursive: true });
    const p = await b.newPage({ viewport: { width: 1290, height: 2796 } });
    await p.setContent(seite(c, i, await ansicht(b, lg, c.oeffnen))); await p.evaluate(() => document.fonts.ready);
    // Überschrift auf die Bildbreite begrenzen
    await p.evaluate(() => { for (const h of document.querySelectorAll('h1,h2')) { h.style.display = 'inline-block'; const w = h.offsetWidth; h.style.display = ''; if (w > 1150) h.style.fontSize = 168 * 1150 / w + 'px'; } });
    await p.screenshot({ path: path.join(ordner, `iphone69_${n}.png`) }); await p.close(); console.log(lg, n);
  })));
  await b.close(); srv.close();
})();
