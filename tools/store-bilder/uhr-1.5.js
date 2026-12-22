// Uhr: Apples offizieller Rahmen „AW Ultra 4“ (PNG, 620 × 940) von developer.apple.com/design/resources, Pfad in UHR_RAHMEN.
// Die Datei gehört nicht ins Repository (Lizenz). Regeln: gerade, unverändert, nichts darüber, kein Schatten (App Store Marketing Guidelines).
// iPhone-Werbebilder zur Apple Watch (1290 × 2796). Die Uhr zeigt echte Aufnahmen aus dem Simulator (appstore/uhr-aufnahmen).
// Aufruf: UHR_RAHMEN=… node uhr-1.5.js <Zielordner>
const {chromium}=require('playwright'),fs=require('fs'),path=require('path');
const W='/home/user/drmuskelcoach/',U=path.join(__dirname,'../../appstore/uhr-aufnahmen/'),OUT=process.argv[2];
const uri=(f,t)=>`data:${t};base64,`+fs.readFileSync(f).toString('base64');
const os=uri(W+'fonts/oswald.woff','font/woff'),foto=f=>uri(W+'videos/'+f,'image/jpeg');
const rahmen=uri(process.env.UHR_RAHMEN||(()=>{throw Error('UHR_RAHMEN fehlt: Pfad zu Apples Uhr-Rahmen')})(),'image/png');
const x=(l,d,e)=>l==='de'?d:e;
const uhr=(l,s,b,left,top)=>`<div class=w style="width:${b}px;left:${left}px;top:${top}px"><img class=a src="${uri(`${U}${l}_${s}.png`,'image/png')}"><img class=r src="${rahmen}"></div>`;
const bild=(f,cap,top=800,h=900,y=12)=>`<div class=ph style="top:${top}px;height:${h}px;--y:${y}%"><img src="${foto(f)}"><span>▶ ${cap}</span></div>`;
const S=l=>[
 {t:x(l,['Lass dein Handy','im Spind'],['Leave your phone','in the locker']),s:x(l,'Starte dein Training nur mit deiner Apple Watch – ganz ohne Handy','Start your workout with just your Apple Watch – no phone needed'),
  b:bild('hammer-curls.jpg',x(l,'Hammercurls','Hammer curls'))+uhr(l,'start',800,245,1330)+`<div class=hint style="right:50px;top:1130px">🔒 ${x(l,'Handy im Spind','Phone in the locker')}</div>`,
  p:x(l,['⌚ Nur mit der Uhr','❤️ Pulszonen','🏋️ Dein Plan'],['⌚ Just your watch','❤️ HR zones','🏋️ Your plan'])},
 {t:x(l,['Mehr Gewicht?','Krone drehen.'],['More weight?','Turn the crown.']),s:x(l,'Gewicht direkt an der Uhr ändern, Satz abhaken – die Pause startet von selbst','Change the weight on your watch, tick off your set – rest starts by itself'),
  b:bild('w/bankdruecken.jpg',x(l,'Bankdrücken','Bench press'),800,860,38)+uhr(l,'gewicht_65',610,30,1600)+uhr(l,'pause',610,655,1600),
  p:x(l,['🏋️ Satz für Satz','⏱️ Satzpause','❤️ Puls live'],['🏋️ Set by set','⏱️ Rest timer','❤️ Live HR'])},
 {t:x(l,['Essen eintragen','am Handgelenk'],['Log your food','on your wrist']),s:x(l,'Lebensmittel antippen, Menge mit der Krone einstellen, speichern','Tap a food, set the amount with the crown, save'),
  b:uhr(l,'essen',530,80,880)+uhr(l,'menge_300',530,690,880)+uhr(l,'gespeichert',530,560,1730)+`<div class=st style="left:210px;top:790px"><b>1</b>${x(l,'Antippen','Tap')}</div><div class=st style="left:70px;top:1960px"><b>3</b>${x(l,'Gespeichert','Saved')}</div><div class=st style="left:800px;top:790px"><b>2</b>${x(l,'Krone drehen','Turn crown')}</div>`,
  p:x(l,['👆 Antippen','🎙️ Oder sprechen','📖 Im Tagebuch'],['👆 Tap','🎙️ Or speak','📖 In your diary'])}];
const css=`@font-face{font-family:Osw;src:url(${os});font-weight:200 700}*{box-sizing:border-box;margin:0}body{width:1290px;height:2796px;overflow:hidden;position:relative;padding-top:112px;font-family:Inter;color:#fff;background:radial-gradient(900px 700px at 50% 27%,#3c4d12 0,#1b230d 45%,transparent 75%),linear-gradient(#0c110b,#0a0d0a)}
h1{font:700 156px/1.1 Osw;text-transform:uppercase;text-align:center;letter-spacing:-1px;white-space:nowrap;width:max-content;margin:0 auto}h1 em{font-style:normal;color:#c8ff3d;text-shadow:0 0 50px #c8ff3d66}.nb{margin:0 auto 24px;width:max-content;padding:0 28px;background:#c8ff3d;color:#0b0f14;border-radius:60px;font:800 32px/60px Inter;letter-spacing:5px}
.sub{font:500 50px/1.4 Inter;text-align:center;color:#e4e8df;width:1080px;margin:34px auto 0}
.ph{position:absolute;left:70px;width:1150px;border-radius:64px;border:4px solid #5f7a1f;overflow:hidden;transform:rotate(-3deg)}.ph img{width:100%;height:100%;object-fit:cover;object-position:50% var(--y,12%)}.ph span{position:absolute;left:40px;top:40px;background:#0b0f14d9;border-radius:60px;padding:16px 36px;font:700 40px Inter}
.w{position:absolute;z-index:2;aspect-ratio:620/940}.w img{position:absolute}.r{inset:0;width:100%}.a{left:15.968%;top:22.66%;width:68.065%}

.hint{position:absolute;z-index:5;background:#12170ef2;border:3px solid #5f7a1f;border-radius:36px;padding:26px 38px;font:700 44px Inter;transform:rotate(3deg)}
.st{position:absolute;z-index:5;display:flex;align-items:center;gap:20px;font:700 50px Inter;white-space:nowrap}.st b{background:#c8ff3d;color:#0b0f14;width:76px;height:76px;border-radius:50%;text-align:center;font:800 46px/76px Inter}
.pl{position:absolute;z-index:6;bottom:118px;left:0;right:0;display:flex;justify-content:center;gap:26px}.pl span{border:3px solid #5f7a1f;background:#12170e;border-radius:80px;padding:26px 38px;font:600 42px Osw;white-space:nowrap}.pl span:first-child{background:#c8ff3d;color:#0b0f14}.fn{position:absolute;z-index:6;bottom:48px;left:0;right:0;text-align:center;font:500 30px Inter;color:#b9c0b2}`;
(async()=>{const b=await chromium.launch(),p=await b.newPage({viewport:{width:1290,height:2796}});
 for(const l of['de','en'])for(const[i,c]of S(l).entries()){
  await p.setContent(`<meta charset=utf-8><style>${css}</style><div class=nb>${x(l,'NEU','NEW')}</div><h1>${c.t[0]}<br><em>${c.t[1]}</em></h1><div class=sub>${c.s}</div>${c.b}<div class=pl>${c.p.map(q=>`<span>${q}</span>`).join('')}</div><div class=fn>${x(l,'Vollversion im Abo','Full version by subscription')}</div>`);
  await p.evaluate(async()=>{await document.fonts.ready;const h=document.querySelector('h1');for(let z=156;h.offsetWidth>1190&&z>90;z-=2)h.style.fontSize=z-2+'px'});
  await p.screenshot({path:`${OUT}/${l}_watch_${i+1}.png`})}
 await b.close()})();
