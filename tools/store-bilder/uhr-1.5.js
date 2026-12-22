// iPhone-Werbebilder zur Apple Watch (1290 × 2796). Die Uhr zeigt echte Aufnahmen aus dem Simulator (appstore/uhr-aufnahmen).
// Aufruf: node uhr-1.5.js <Zielordner>
const {chromium}=require('playwright'),fs=require('fs'),path=require('path');
const W='/home/user/drmuskelcoach/',U=path.join(__dirname,'../../appstore/uhr-aufnahmen/'),OUT=process.argv[2];
const uri=(f,t)=>`data:${t};base64,`+fs.readFileSync(f).toString('base64');
const os=uri(W+'fonts/oswald.woff','font/woff'),foto=f=>uri(W+'videos/'+f,'image/jpeg');
const x=(l,d,e)=>l==='de'?d:e;
const uhr=(l,s,b,left,top,rot=0,z=2)=>`<div class=w style="width:${b}px;left:${left}px;top:${top}px;transform:rotate(${rot}deg);z-index:${z};--u:${b/100}px"><div class=band></div><div class="band u"></div><div class=c></div><div class=g><img src="${uri(`${U}${l}_${s}.png`,'image/png')}"></div></div>`;
const bild=(f,cap,top=800,h=900,y=12)=>`<div class=ph style="top:${top}px;height:${h}px;--y:${y}%"><img src="${foto(f)}"><span>▶ ${cap}</span></div>`;
const S=l=>[
 {t:x(l,['Lass dein Handy','im Spind'],['Leave your phone','in the locker']),s:x(l,'Starte dein Training nur mit deiner Apple Watch – ganz ohne Handy','Start your workout with just your Apple Watch – no phone needed'),
  b:bild('hammer-curls.jpg',x(l,'Hammercurls','Hammer curls'))+uhr(l,'start',690,300,1510)+`<div class=hint style="right:50px;top:1340px">🔒 ${x(l,'Handy im Spind','Phone in the locker')}</div>`,
  p:x(l,['⌚ Nur mit der Uhr','❤️ Pulszonen','🏋️ Dein Plan'],['⌚ Just your watch','❤️ HR zones','🏋️ Your plan'])},
 {t:x(l,['Satz fertig?','Einmal tippen.'],['Set done?','Just one tap.']),s:x(l,'Gewicht mit der Krone ändern, Satz abhaken – die Pause startet von selbst','Change the weight with the crown, tick off your set – rest starts by itself'),
  b:bild('w/bankdruecken.jpg',x(l,'Bankdrücken','Bench press'),800,860,38)+uhr(l,fs.existsSync(`${U}${l}_satz-unten.png`)?'satz-unten':'satz',600,60,1420,-4,3)+uhr(l,'pause',500,730,1800,5,2),
  p:x(l,['✓ Satz fertig','⏱️ Satzpause','❤️ Puls live'],['✓ Set done','⏱️ Rest timer','❤️ Live HR'])},
 {t:x(l,['Essen eintragen','am Handgelenk'],['Log your food','on your wrist']),s:x(l,'Lebensmittel antippen, Menge mit der Krone einstellen, speichern','Tap a food, set the amount with the crown, save'),
  b:uhr(l,'essen',480,60,850,-5,1)+uhr(l,'menge_300',640,325,1290,0,3)+uhr(l,'gespeichert',480,750,1890,5,2)+`<div class=st style="left:560px;top:930px"><b>1</b>${x(l,'Antippen','Tap')}</div><div class=st style="left:60px;top:2060px"><b>3</b>${x(l,'Gespeichert','Saved')}</div><div class=st style="left:800px;top:1090px"><b>2</b>${x(l,'Krone drehen','Turn crown')}</div>`,
  p:x(l,['👆 Antippen','🎙️ Oder sprechen','📖 Im Tagebuch'],['👆 Tap','🎙️ Or speak','📖 In your diary'])}];
const css=`@font-face{font-family:Osw;src:url(${os});font-weight:200 700}*{box-sizing:border-box;margin:0}body{width:1290px;height:2796px;overflow:hidden;position:relative;padding-top:112px;font-family:Inter;color:#fff;background:radial-gradient(900px 700px at 50% 27%,#3c4d12 0,#1b230d 45%,transparent 75%),linear-gradient(#0c110b,#0a0d0a)}
h1{font:700 156px/1.1 Osw;text-transform:uppercase;text-align:center;letter-spacing:-1px;white-space:nowrap;width:max-content;margin:0 auto}h1 em{font-style:normal;color:#c8ff3d;text-shadow:0 0 50px #c8ff3d66}.nb{margin:0 auto 24px;width:max-content;padding:0 28px;background:#c8ff3d;color:#0b0f14;border-radius:60px;font:800 32px/60px Inter;letter-spacing:5px}
.sub{font:500 50px/1.4 Inter;text-align:center;color:#e4e8df;width:1080px;margin:34px auto 0}
.ph{position:absolute;left:70px;width:1150px;border-radius:64px;border:4px solid #5f7a1f;overflow:hidden;transform:rotate(-3deg)}.ph img{width:100%;height:100%;object-fit:cover;object-position:50% var(--y,12%)}.ph span{position:absolute;left:40px;top:40px;background:#0b0f14d9;border-radius:60px;padding:16px 36px;font:700 40px Inter}
.w{position:absolute}.g{position:relative;border-radius:calc(var(--u)*27);background:linear-gradient(145deg,#5a5e5c,#1b1d1c 45%,#0d0e0e);padding:calc(var(--u)*4.5);box-shadow:0 50px 120px #000d,inset 0 0 10px #aaa7}.g img{display:block;width:100%;border-radius:calc(var(--u)*22.5)}
.band{position:absolute;left:13%;width:74%;height:calc(var(--u)*30);top:calc(var(--u)*-20);border-radius:calc(var(--u)*12) calc(var(--u)*12) 0 0;background:linear-gradient(90deg,#161a16,#2c322b 50%,#161a16)}.band.u{top:auto;bottom:calc(var(--u)*-20);border-radius:0 0 calc(var(--u)*12) calc(var(--u)*12)}
.c{position:absolute;right:calc(var(--u)*-4);top:30%;width:calc(var(--u)*6);height:calc(var(--u)*19);border-radius:calc(var(--u)*2);background:repeating-linear-gradient(#777 0 5px,#333 5px 10px);box-shadow:0 0 60px #c8ff3d99}
.hint{position:absolute;z-index:5;background:#12170ef2;border:3px solid #5f7a1f;border-radius:36px;padding:26px 38px;font:700 44px Inter;transform:rotate(3deg)}
.st{position:absolute;z-index:5;display:flex;align-items:center;gap:20px;font:700 50px Inter;white-space:nowrap}.st b{background:#c8ff3d;color:#0b0f14;width:76px;height:76px;border-radius:50%;text-align:center;font:800 46px/76px Inter}
.pl{position:absolute;z-index:6;bottom:118px;left:0;right:0;display:flex;justify-content:center;gap:26px}.pl span{border:3px solid #5f7a1f;background:#12170e;border-radius:80px;padding:26px 38px;font:600 42px Osw;white-space:nowrap}.pl span:first-child{background:#c8ff3d;color:#0b0f14}.fn{position:absolute;z-index:6;bottom:48px;left:0;right:0;text-align:center;font:500 30px Inter;color:#b9c0b2}`;
(async()=>{const b=await chromium.launch(),p=await b.newPage({viewport:{width:1290,height:2796}});
 for(const l of['de','en'])for(const[i,c]of S(l).entries()){
  await p.setContent(`<meta charset=utf-8><style>${css}</style><div class=nb>${x(l,'NEU','NEW')}</div><h1>${c.t[0]}<br><em>${c.t[1]}</em></h1><div class=sub>${c.s}</div>${c.b}<div class=pl>${c.p.map(q=>`<span>${q}</span>`).join('')}</div><div class=fn>${x(l,'Vollversion im Abo','Full version by subscription')}</div>`);
  await p.evaluate(async()=>{await document.fonts.ready;const h=document.querySelector('h1');for(let z=156;h.offsetWidth>1190&&z>90;z-=2)h.style.fontSize=z-2+'px'});
  await p.screenshot({path:`${OUT}/${l}_watch_${i+1}.png`})}
 await b.close()})();
