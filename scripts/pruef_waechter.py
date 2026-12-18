"""Prüf-Wächter: fragt den App-Store-Status ab und meldet Änderungen als Kommentar im GitHub-Issue
(GitHub schickt dem Repo-Besitzer dafür eine E-Mail bzw. Push-Mitteilung)."""
import os, time, json, subprocess, jwt, requests
APP='6848145267'; TITLE='📱 App-Store-Status (Prüf-Wächter)'; REPO=os.environ['GITHUB_REPOSITORY']
key=os.environ['KEY_P8']
if 'BEGIN PRIVATE KEY' not in key:
    import base64; key=base64.b64decode(key).decode()
tok=jwt.encode({'iss':os.environ['ISSUER'],'iat':int(time.time()),'exp':int(time.time())+600,'aud':'appstoreconnect-v1'},key,algorithm='ES256',headers={'kid':os.environ['KEY_ID'],'typ':'JWT'})
H={'Authorization':'Bearer '+tok}
r=requests.get(f'https://api.appstoreconnect.apple.com/v1/apps/{APP}/appStoreVersions',params={'limit':3,'fields[appStoreVersions]':'versionString,appStoreState,appVersionState,createdDate'},headers=H,timeout=30); r.raise_for_status()
DE={'WAITING_FOR_REVIEW':'⏳ Warten auf Prüfung','IN_REVIEW':'🔍 Wird gerade geprüft','PENDING_DEVELOPER_RELEASE':'✅ GENEHMIGT – bitte in App Store Connect auf „Veröffentlichen“ tippen',
 'READY_FOR_SALE':'🟢 Im App Store','READY_FOR_DISTRIBUTION':'🟢 Im App Store','REJECTED':'❌ ABGELEHNT – Grund in App Store Connect unter App-Prüfung','METADATA_REJECTED':'❌ Texte/Bilder abgelehnt',
 'DEVELOPER_REJECTED':'↩️ Von dir zurückgezogen','PREPARE_FOR_SUBMISSION':'📝 In Vorbereitung','PROCESSING_FOR_DISTRIBUTION':'⚙️ Wird für den Store vorbereitet','ACCEPTED':'✅ Genehmigt',
 'INVALID_BINARY':'❌ Build ungültig','PENDING_APPLE_RELEASE':'⏳ Wartet auf Apple'}
rows=[]
for v in r.json().get('data',[]):
    a=v['attributes']; st=a.get('appVersionState') or a.get('appStoreState')
    rows.append((a['versionString'],st))
state='; '.join(f'{v}={s}' for v,s in rows)
nice='\n'.join(f'- **Version {v}:** {DE.get(s,s)}' for v,s in rows)
gh=lambda *a: subprocess.run(['gh',*a,'-R',REPO],capture_output=True,text=True)
lst=json.loads(gh('issue','list','--state','all','--search',f'in:title Prüf-Wächter','--json','number,body,state').stdout or '[]')
MARK='<!--state:'
if not lst:
    gh('issue','create','--title',TITLE,'--body',f'Automatischer Wächter für Dr. Muskel Coach – prüft alle 30 Minuten den Status bei Apple und schreibt hier bei jeder Änderung einen Kommentar (dafür kommt eine E-Mail von GitHub).\n\n{nice}\n\n{MARK}{state}-->')
    print('angelegt',state); raise SystemExit
iss=lst[0]; body=iss['body'] or ''
old=body.split(MARK,1)[1].split('-->',1)[0] if MARK in body else ''
print('alt:',old,'| neu:',state)
if old!=state:
    gh('issue','comment',str(iss['number']),'--body',f'**Neuer Status bei Apple** ({time.strftime("%d.%m.%Y %H:%M",time.gmtime(time.time()+3600))} Uhr):\n\n{nice}')
    nb=(body.split(MARK,1)[0] if MARK in body else body+'\n\n')+f'{MARK}{state}-->'
    gh('issue','edit',str(iss['number']),'--body',nb)
    if iss.get('state')=='CLOSED': gh('issue','reopen',str(iss['number']))
