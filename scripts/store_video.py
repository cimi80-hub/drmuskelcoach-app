"""Lädt die App-Vorschau-Videos (appstore/previews/<Sprache>.mp4) in die Bearbeitungsversion hoch.
Reicht nichts ein. Aufruf: python3 store_video.py <Version>"""
import base64, hashlib, os, pathlib, sys, time
import jwt, requests

APP, API, TYP = '6848145267', 'https://api.appstoreconnect.apple.com/v1', 'IPHONE_67'
key = os.environ['KEY_P8']
if 'BEGIN PRIVATE KEY' not in key:
    key = base64.b64decode(key).decode()


def api(m, pfad, **kw):
    t = int(time.time())
    tok = jwt.encode({'iss': os.environ['ISSUER'], 'iat': t, 'exp': t + 600, 'aud': 'appstoreconnect-v1'},
                     key, algorithm='ES256', headers={'kid': os.environ['KEY_ID'], 'typ': 'JWT'})
    r = requests.request(m, f'{API}/{pfad}', headers={'Authorization': f'Bearer {tok}'}, timeout=60, **kw)
    if not r.ok:
        sys.exit(f'{m} {pfad}: {r.status_code} {r.text[:800]}')
    return r.json().get('data') if r.content else None


version = sys.argv[1]
v = [x for x in api('GET', f'apps/{APP}/appStoreVersions', params={'limit': 5}) if x['attributes']['versionString'] == version]
if not v:
    sys.exit(f'Version {version} nicht gefunden')
print(version, v[0]['attributes'].get('appVersionState'), 'Freigabe:', v[0]['attributes'].get('releaseType'))
offen = {}
for loc in api('GET', f"appStoreVersions/{v[0]['id']}/appStoreVersionLocalizations"):
    sprache = loc['attributes']['locale']
    f = pathlib.Path('appstore/previews') / f'{sprache}.mp4'
    if not f.exists():
        continue
    d, name = f.read_bytes(), f'vorschau_{version}_{sprache}.mp4'
    saetze = [s for s in api('GET', f"appStoreVersionLocalizations/{loc['id']}/appPreviewSets") if s['attributes']['previewType'] == TYP]
    satz = saetze[0] if saetze else api('POST', 'appPreviewSets', json={'data': {'type': 'appPreviewSets', 'attributes': {'previewType': TYP},
        'relationships': {'appStoreVersionLocalization': {'data': {'type': 'appStoreVersionLocalizations', 'id': loc['id']}}}}})
    alt = api('GET', f"appPreviewSets/{satz['id']}/appPreviews")
    print(sprache, 'bisher:', [(a['attributes']['fileName'], (a['attributes'].get('assetDeliveryState') or {}).get('state')) for a in alt])
    for a in alt:  # nur eigene frühere Uploads derselben Version ersetzen
        if a['attributes']['fileName'] == name:
            api('DELETE', f"appPreviews/{a['id']}")
    p = api('POST', 'appPreviews', json={'data': {'type': 'appPreviews', 'attributes': {'fileName': name, 'fileSize': len(d), 'mimeType': 'video/mp4', 'previewFrameTimeCode': '00:00:03:00'},
        'relationships': {'appPreviewSet': {'data': {'type': 'appPreviewSets', 'id': satz['id']}}}}})
    for op in p['attributes']['uploadOperations']:
        requests.request(op['method'], op['url'], data=d[op['offset']:op['offset'] + op['length']],
                         headers={h['name']: h['value'] for h in op['requestHeaders']}, timeout=300).raise_for_status()
    api('PATCH', f"appPreviews/{p['id']}", json={'data': {'type': 'appPreviews', 'id': p['id'], 'attributes': {'uploaded': True, 'sourceFileChecksum': hashlib.md5(d).hexdigest()}}})
    offen[sprache] = p['id']
    print(sprache, 'hochgeladen', len(d))
if not offen:
    sys.exit('Keine Videos gefunden')
ok = True
ende = time.time() + 900
while offen and time.time() < ende:
    time.sleep(20)
    for s, i in list(offen.items()):
        st = api('GET', f'appPreviews/{i}')['attributes'].get('assetDeliveryState') or {}
        if st.get('state') in ('COMPLETE', 'FAILED'):
            print(s, st)
            ok &= st['state'] == 'COMPLETE'
            del offen[s]
print('Noch in Verarbeitung:', offen) if offen else print('Fertig')
sys.exit(0 if ok else 1)
