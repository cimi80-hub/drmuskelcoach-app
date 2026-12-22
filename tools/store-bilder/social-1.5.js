// Clip für Social Media zur Apple Watch (1080 × 1920, 30 Bilder/s). Zeigt Geräterahmen und ist deshalb KEINE App-Vorschau (Apple 2.3.4).
// Aufruf: node social-1.5.js <de|en> <Arbeitsordner> [Sekunden,…  → nur Standbilder]
const {chromium}=require('playwright'),fs=require('fs'),path=require('path'),{execFileSync}=require('child_process');
const LG=process.argv[2]||'de',DIR=process.argv[3],STILL=process.argv[4]?process.argv[4].split(',').map(Number):null,FPS=30,T=25;
const W='/home/user/drmuskelcoach/',U=path.join(__dirname,'../../appstore/uhr-aufnahmen/');
const uri=(f,t)=>`data:${t};base64,`+fs.readFileSync(f).toString('base64'),x=(d,e)=>LG==='en'?e:d;
const F=path.join(DIR,'f_'+LG),V=path.join(DIR,'uebung');fs.mkdirSync(F,{recursive:true});fs.mkdirSync(V,{recursive:true});
const VID={a:'hammer-curls',b:'bankdruecken'};
for(const k in VID)if(!fs.existsSync(`${V}/${k}_001.jpg`))execFileSync('ffmpeg',['-v','error','-y','-i',`${W}videos/${VID[k]}.mp4`,'-vf','fps=15,scale=540:-2','-q:v','3',`${V}/${k}_%03d.jpg`]);
const vids=Object.fromEntries(Object.keys(VID).map(k=>[k,fs.readdirSync(V).filter(f=>f.startsWith(k+'_')).sort().map(f=>uri(`${V}/${f}`,'image/jpeg'))]));
const names=['start','satz','satz-unten','satz2','pause','fertig','essen','gespeichert',...['62.5','63','63.5','64','64.5','65'].map(k=>'gewicht_'+k),...[250,255,260,265,270,275,280,285,290,295,300].map(g=>'menge_'+g)];
const shots=Object.fromEntries(names.map(n=>[n,uri(`${U}${LG}_${n}.png`,'image/png')]));
// [ab Sekunde, Ansicht der Uhr]
const seq=[[0,'start'],[3,'satz'],[4,'satz-unten'],[5.4,'pause'],[7.6,'gewicht_62.5'],...['63','63.5','64','64.5','65'].map((k,i)=>[8.4+i*.2,'gewicht_'+k]),[10.4,'essen'],
 ...[250,255,260,265,270,275,280,285,290,295,300].map((g,i)=>[12.4+(i?.6+i*.11:0),'menge_'+g]),[15,'gespeichert'],[17.2,'fertig']];
// Fingertipps: [Sekunde, x, y] in Anteilen des Uhr-Bildes; Kronendrehung: [von, bis]
const taps=JSON.parse(fs.readFileSync(path.join(__dirname,'social-tipper.json'))),crown=[[8.3,9.5],[12.9,14.2]];
const caps=[[0,x('Training?','Workout?'),x('Nur mit der Uhr','Just your watch')],[3,x('Satz fertig','Set done'),x('Einmal tippen','One tap')],[5.4,x('Pause','Rest'),x('startet von selbst','starts by itself')],[7.6,x('Mehr Gewicht?','More weight?'),x('Krone drehen','Turn the crown')],
 [10.4,x('Und das Essen?','And your food?'),x('Antippen','Tap it')],[12.4,x('Menge','Amount'),x('mit der Krone','with the crown')],[15,x('Gespeichert','Saved'),x('Steht im Tagebuch','It’s in your diary')],[17.2,x('Geschafft','Done'),x('Alles ohne Handy','All without your phone')],
 [19.4,x('Dein Handy?','Your phone?'),x('Bleibt im Spind','Stays in the locker')]];
const html=`<meta charset=utf-8><style>@font-face{font-family:Osw;src:url(${uri(W+'fonts/oswald.woff','font/woff')});font-weight:200 700}*{box-sizing:border-box;margin:0}body{width:1080px;height:1920px;overflow:hidden;background:#0a0d0a;color:#fff;font-family:Inter;position:relative}
#bg{position:absolute;inset:0;width:100%;height:100%;object-fit:cover;opacity:.85}#sh{position:absolute;inset:0;background:linear-gradient(#0a0d0ae6 0,#0a0d0a55 30%,#0a0d0a33 60%,#0a0d0af2)}
#cap{position:absolute;top:150px;left:0;right:0;text-align:center;z-index:9}#cap b,#cap i{display:block;font:700 118px/1.14 Osw;text-transform:uppercase;font-style:normal;white-space:nowrap;text-shadow:0 6px 30px #000}#cap i{color:#c8ff3d;font-size:96px}
#w{position:absolute;left:165px;top:660px;width:750px;--u:7.5px}.g{position:relative;border-radius:calc(var(--u)*27);background:linear-gradient(145deg,#6a6e6c,#1b1d1c 45%,#0d0e0e);padding:calc(var(--u)*4.5);box-shadow:0 50px 120px #000}.g img{display:block;width:100%;border-radius:calc(var(--u)*22.5)}
.band{position:absolute;left:13%;width:74%;height:260px;top:-190px;border-radius:75px 75px 0 0;background:linear-gradient(90deg,#161a16,#2c322b 50%,#161a16)}.band.u{top:auto;bottom:-190px;border-radius:0 0 75px 75px}
#cr{position:absolute;right:-26px;top:30%;width:38px;height:120px;border-radius:12px;background:repeating-linear-gradient(#888 0 5px,#333 5px 10px)}#tap{position:absolute;width:92px;height:92px;margin:-46px;border-radius:50%;background:#ffffff66;border:4px solid #fff;opacity:0}
#L{position:absolute;inset:0;background:linear-gradient(#141a10,#0a0d0a);display:none}.lk{position:absolute;top:560px;width:400px;height:960px;background:linear-gradient(90deg,#39443a,#4b584b 50%,#39443a);border:6px solid #1c231c;border-radius:10px}.sl{position:absolute;left:28%;right:28%;height:9px;border-radius:5px;background:#1c231c}
#in{position:absolute;inset:0;background:linear-gradient(90deg,#070907,#161c15 50%,#070907);box-shadow:inset 0 0 90px #000}#in .sf{position:absolute;left:0;right:0;top:640px;height:18px;background:#3b463b}#ph{position:absolute;left:112px;top:276px;width:176px;height:364px;border-radius:32px;background:#000;border:7px solid #5a5f5c;transform:rotate(-3deg);transform-origin:50% 100%;overflow:hidden;display:flex;align-items:center;justify-content:center}#ph img{width:92px;border-radius:22px}
#dr{position:absolute;inset:-6px;transform-origin:0 50%}#dr.lk{top:-6px;left:-6px}#no{position:absolute;left:50%;top:190px;transform:translateX(-50%);background:#c8ff3d;color:#0b0f14;border-radius:14px;padding:6px 26px;font:700 52px Osw}#hd{position:absolute;right:34px;top:470px;width:34px;height:120px;border-radius:14px;background:linear-gradient(90deg,#aab0aa,#5d645d)}
#fl{position:absolute;bottom:120px;left:0;right:0;text-align:center;opacity:0}#fl b{display:flex;justify-content:center;align-items:center;gap:26px;font:700 74px Osw;text-transform:uppercase}#fl b img{width:104px;border-radius:24px}#fl span{display:block;font:600 40px/1.5 Inter;margin-top:14px;color:#c8ff3d}#fl u{display:block;text-decoration:none;font:500 28px Inter;color:#b9c0b2;margin-top:12px}</style>
<img id=bg><div id=sh></div><div id=w><div class=band></div><div class="band u"></div><div id=cr></div><div class=g><img id=s><div id=tap></div></div></div>
<div id=L>${[-74,744].map(l=>`<div class=lk style="left:${l}px">${[90,115,140].map(t=>`<div class=sl style="top:${t}px"></div>`).join('')}</div>`).join('')}<div class=lk style="left:340px;perspective:1500px"><div id=in><div class=sf></div><div id=ph><img src="${uri(W+'icon-192.png','image/png')}"></div></div><div id=dr class=lk>${[90,115,140].map(t=>`<div class=sl style="top:${t}px"></div>`).join('')}<div id=no>15</div><div id=hd></div></div></div>
<div id=fl><b><img src="${uri(W+'icon-192.png','image/png')}">Dr. Muskel Coach</b><span>${x('Neu in Version 1.5 für Apple Watch','New in version 1.5 for Apple Watch')}</span><u>${x('Vollversion im Abo','Full version by subscription')}</u></div></div><div id=cap><b></b><i></i></div>`;
const draw=async([t,D])=>{const $=i=>document.getElementById(i),e=v=>v<0?0:v>1?1:v*v*(3-2*v),last=(a,t)=>a.filter(q=>q[0]<=t+1e-6).pop();
 const set=(i,s)=>{if(i.dataset.k!==s[0]){i.dataset.k=s[0];i.src=s[1];return i.decode()}},L=t>=19.4,c=last(D.caps,t),k=$('cap'),a=e((t-c[0])/.22+(c[0]?0:1));
 k.children[0].textContent=c[1];k.children[1].textContent=c[2];k.style.opacity=a;k.style.transform=`translateY(${(1-a)*36}px)`;$('L').style.display=L?'block':'none';
 if(!L){const v=t<3?'a':'b',n=D.vids[v].length,i=Math.floor((t-(t<3?0:3))*15)%(2*n-2),j=i<n?i:2*n-2-i;const q=last(D.seq,t);await Promise.all([set($('bg'),[v+j,D.vids[v][j]]),set($('s'),[q[1],D.shots[q[1]]])]);
  $('w').style.transform=`scale(${1+.02*Math.sin(t*1.3)}) rotate(${1.2*Math.sin(t*.8)}deg)`;const cr=D.crown.some(z=>t>=z[0]&&t<z[1]);$('cr').style.backgroundPositionY=cr?-(t*90%10)+'px':'0';$('cr').style.boxShadow=cr?'0 0 60px 14px #c8ff3d':'none';
  const p=D.taps.find(z=>t>=z[0]-.3&&t<z[0]+.12);const tp=$('tap');if(p){const m=(t-p[0]+.3)/.42,im=$('s');tp.style.left=im.offsetLeft+p[1]*im.offsetWidth+'px';tp.style.top=im.offsetTop+p[2]*im.offsetHeight+'px';tp.style.opacity=Math.min(1,m*4,(1-m)*4);tp.style.transform=`scale(${1.25-.35*e(m*1.4)})`}else tp.style.opacity=0}
 else{const u=t-19.4,r=e((u-.9)/1);$('dr').style.transform=`rotateY(${-112*(1-r)}deg)`;for(const q of['no','hd'])$(q).style.visibility=112*(1-r)>80?'hidden':'visible';const h=u>1.9&&u<2.2?Math.sin((u-1.9)*60)*5*(1-(u-1.9)/.3):0;$('L').style.transform=`translateX(${h}px)`;$('fl').style.opacity=e((u-2.3)/.4)}};
(async()=>{const b=await chromium.launch(),N=Math.round(T*FPS),list=STILL?STILL.map(t=>Math.round(t*FPS)):[...Array(N).keys()],D={caps,seq,vids,shots,taps,crown};
 await Promise.all([0,1,2,3].map(async w=>{const p=await b.newPage({viewport:{width:1080,height:1920}});await p.setContent(html);await p.evaluate(d=>{window.D=d;return document.fonts.ready},D);await p.evaluate(s=>{window.draw=eval(s)},'('+draw.toString()+')');
  // zusammenhängende Abschnitte je Seite
  const n=Math.ceil(list.length/4);for(const i of list.slice(w*n,w*n+n)){await p.evaluate(t=>draw([t,D]),i/FPS);await p.screenshot({path:`${F}/${String(i).padStart(4,'0')}.jpg`,type:'jpeg',quality:93})}}));
 await b.close()})();
