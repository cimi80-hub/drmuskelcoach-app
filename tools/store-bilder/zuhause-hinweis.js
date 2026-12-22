// Ersetzt im Bild „Training zu Hause“ den Hinweis „Auch in der Gratis-Version“: Training zu Hause gehört zur Vollversion (openHomeEx in index.html).
// Aufruf: node zuhause-hinweis.js <de|en> <Bild.png>   (überschreibt das Bild)
const {chromium}=require('playwright'),fs=require('fs');const [l,f]=process.argv.slice(2),b64=(p,t)=>`data:${t};base64,`+fs.readFileSync(p).toString('base64');
(async()=>{const b=await chromium.launch(),p=await b.newPage({viewport:{width:1290,height:2796}});
 await p.setContent(`<style>@font-face{font-family:Osw;src:url(${b64('/home/user/drmuskelcoach/fonts/oswald.woff','font/woff')});font-weight:200 700}*{margin:0}img{position:absolute}div{position:absolute;box-sizing:border-box;left:219px;top:2589px;width:${l==='de'?646:589}px;height:126px;border-radius:63px;background:#c6f633;color:#0b0f14;font:600 50px/126px Osw;text-align:center;white-space:nowrap}</style><img src="${b64(f,'image/png')}"><div>🏠 ${l==='de'?'Nur Matte und Stuhl':'Just a mat and a chair'}</div>`);
 await p.evaluate(()=>document.fonts.ready);await p.screenshot({path:f});await b.close()})();
