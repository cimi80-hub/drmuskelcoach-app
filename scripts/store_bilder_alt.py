"""Entfernt in der Bearbeitungsversion Bilder, die es im Repo so nicht mehr gibt (andere Prüfsumme),
damit deliver danach nur die neuen hochladen muss. Reicht nichts ein. Aufruf: python3 store_bilder_alt.py <Version>"""
import base64, hashlib, os, pathlib, sys, time
import jwt, requests

APP, API = '6848145267', 'https://api.appstoreconnect.apple.com/v1'
key = os.environ['KEY_P8']
if 'BEGIN PRIVATE KEY' not in key:
    key = base64.b64decode(key).decode()
t = int(time.time())
KOPF = {'Authorization': 'Bearer ' + jwt.encode({'iss': os.environ['ISSUER'], 'iat': t, 'exp': t + 600, 'aud': 'appstoreconnect-v1'},
                                                key, algorithm='ES256', headers={'kid': os.environ['KEY_ID'], 'typ': 'JWT'})}


def api(m, pfad, **params):
    r = requests.request(m, f'{API}/{pfad}', params=params, headers=KOPF, timeout=60)
    r.raise_for_status()
    return r.json()['data'] if r.content else None


version = sys.argv[1]
v = [x for x in api('GET', f'apps/{APP}/appStoreVersions', limit=5) if x['attributes']['versionString'] == version]
if not v:
    sys.exit(print(f'Version {version} gibt es noch nicht, nichts zu tun'))
if v[0]['attributes'].get('appVersionState') not in ('PREPARE_FOR_SUBMISSION', 'DEVELOPER_REJECTED', 'REJECTED', 'METADATA_REJECTED'):
    sys.exit(f"{version} ist gesperrt ({v[0]['attributes'].get('appVersionState')}), nichts geändert")
for loc in api('GET', f"appStoreVersions/{v[0]['id']}/appStoreVersionLocalizations"):
    sprache = loc['attributes']['locale']
    soll = {hashlib.md5(p.read_bytes()).hexdigest() for p in pathlib.Path('appstore/screenshots', sprache).glob('*.[pj][np]g')}
    if not soll:
        continue
    for satz in api('GET', f"appStoreVersionLocalizations/{loc['id']}/appScreenshotSets"):
        for b in api('GET', f"appScreenshotSets/{satz['id']}/appScreenshots", limit=50):
            if b['attributes'].get('sourceFileChecksum') not in soll:
                print('entfernt:', sprache, satz['attributes']['screenshotDisplayType'], b['attributes']['fileName'])
                api('DELETE', f"appScreenshots/{b['id']}")
