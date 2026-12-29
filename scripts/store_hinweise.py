"""Trägt appstore/review/notes-fuer-apple.txt als Anmerkungen für Apples Prüfer in die Bearbeitungsversion ein.
Ändert sonst nichts und reicht nichts ein. Aufruf: python3 store_hinweise.py <Version>"""
import base64, os, pathlib, sys, time
import jwt, requests

APP, API = '6848145267', 'https://api.appstoreconnect.apple.com/v1'
key = os.environ['KEY_P8']
if 'BEGIN PRIVATE KEY' not in key:
    key = base64.b64decode(key).decode()
t = int(time.time())
KOPF = {'Authorization': 'Bearer ' + jwt.encode({'iss': os.environ['ISSUER'], 'iat': t, 'exp': t + 600, 'aud': 'appstoreconnect-v1'},
                                                key, algorithm='ES256', headers={'kid': os.environ['KEY_ID'], 'typ': 'JWT'})}


def api(m, pfad, **kw):
    r = requests.request(m, f'{API}/{pfad}', headers=KOPF, timeout=60, **kw)
    if not r.ok:
        sys.exit(f'{m} {pfad}: {r.status_code}')
    return r.json()['data']


text = pathlib.Path('appstore/review/notes-fuer-apple.txt').read_text().strip()
if len(text) > 4000:
    sys.exit(f'Prüfhinweise zu lang: {len(text)} von höchstens 4000 Zeichen')
v = [x for x in api('GET', f'apps/{APP}/appStoreVersions', params={'limit': 5}) if x['attributes']['versionString'] == sys.argv[1]]
if not v or v[0]['attributes'].get('appVersionState') not in ('PREPARE_FOR_SUBMISSION', 'DEVELOPER_REJECTED', 'REJECTED', 'METADATA_REJECTED'):
    sys.exit('Version fehlt oder ist gesperrt, nichts geändert')
d = api('GET', f"appStoreVersions/{v[0]['id']}/appStoreReviewDetail")
if not d:
    sys.exit('Bei Apple gibt es noch keine Angaben zur Prüfung, bitte zuerst dort anlegen')
print('vorher:', len(d['attributes'].get('notes') or ''), 'Zeichen, Anmeldung erforderlich:', d['attributes'].get('demoAccountRequired'))
api('PATCH', f"appStoreReviewDetails/{d['id']}", json={'data': {'type': 'appStoreReviewDetails', 'id': d['id'], 'attributes': {'notes': text}}})
n = api('GET', f"appStoreVersions/{v[0]['id']}/appStoreReviewDetail")['attributes']
print('nachher:', len(n.get('notes') or ''), 'Zeichen, Anmeldung erforderlich:', n.get('demoAccountRequired'))
sys.exit(0 if (n.get('notes') or '').strip() == text else 'Prüfhinweise weichen ab')
