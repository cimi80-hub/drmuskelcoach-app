"""Räumt alte Entwickler-Zertifikate auf, die frühere automatische Builds angelegt haben.
Jeder Build auf einem frischen GitHub-Mac legt ein neues an; Apple erlaubt nur wenige.
Vertriebs-Zertifikate (App Store) werden NICHT angefasst."""
import os, time, jwt, requests
key=open(os.environ['KEYFILE']).read()
tok=jwt.encode({'iss':os.environ['ISSUER'],'iat':int(time.time()),'exp':int(time.time())+600,'aud':'appstoreconnect-v1'},key,algorithm='ES256',headers={'kid':os.environ['KEY_ID'],'typ':'JWT'})
H={'Authorization':'Bearer '+tok}
r=requests.get('https://api.appstoreconnect.apple.com/v1/certificates',params={'limit':200,'fields[certificates]':'certificateType,displayName,name,expirationDate'},headers=H,timeout=30); r.raise_for_status()
dev=[c for c in r.json().get('data',[]) if c['attributes'].get('certificateType') in ('DEVELOPMENT','IOS_DEVELOPMENT')]
print('Entwickler-Zertifikate gefunden:',len(dev))
for c in dev:
    d=requests.delete('https://api.appstoreconnect.apple.com/v1/certificates/'+c['id'],headers=H,timeout=30)
    print('gelöscht' if d.status_code in (200,204) else f'Fehler {d.status_code}', c['attributes'].get('certificateType'), c['attributes'].get('expirationDate','')[:10])
