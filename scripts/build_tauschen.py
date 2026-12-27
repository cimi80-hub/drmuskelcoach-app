#!/usr/bin/env python3
"""Hängt einen bestimmten Build an eine App-Store-Version und trägt die Neuigkeiten-Texte ein.
Kann vorher die Versionsnummer ändern (dritter Wert: bisherige Nummer), z. B. nach dem Zurückziehen von 1.5.1.
Ändert sonst nichts, zieht nichts zurück und reicht NICHT zur Prüfung ein. Vergleicht Texte, Bilder und Videos vorher und nachher."""
import os, sys, time, json, base64, urllib.request, urllib.error

BUNDLE = 'com.drmuskelcoach.app'
API = 'https://api.appstoreconnect.apple.com'
EDITIERBAR = ('PREPARE_FOR_SUBMISSION', 'DEVELOPER_REJECTED', 'REJECTED', 'METADATA_REJECTED', 'INVALID_BINARY')

def tok():
    import jwt  # PyJWT
    p8 = os.environ['KEY_P8']
    if 'BEGIN PRIVATE KEY' not in p8: p8 = base64.b64decode(p8).decode()
    now = int(time.time())
    return jwt.encode({'iss': os.environ['ISSUER'], 'iat': now, 'exp': now + 600, 'aud': 'appstoreconnect-v1'}, p8, algorithm='ES256', headers={'kid': os.environ['KEY_ID'], 'typ': 'JWT'})

def call(method, path, body=None):
    rq = urllib.request.Request(API + path, method=method, data=json.dumps(body).encode() if body else None,
                                headers={'Authorization': 'Bearer ' + tok(), 'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(rq, timeout=60) as r:
            t = r.read(); return json.loads(t) if t else {}
    except urllib.error.HTTPError as e:
        raise SystemExit(f'❌ {method} {path} → {e.code}: {e.read().decode()[:1500]}')

def bestand(vid, call):
    """Alles an der Version, was sich nicht ändern darf"""
    out = {}
    for l in call('GET', f'/v1/appStoreVersions/{vid}/appStoreVersionLocalizations')['data']:
        a = dict(l['attributes']); a.pop('whatsNew', None); d = {'texte': a}
        for art, teil in (('appScreenshotSets', 'appScreenshots'), ('appPreviewSets', 'appPreviews')):
            d[art] = {x['id']: [y['id'] for y in call('GET', f"/v1/{art}/{x['id']}/{teil}?limit=50")['data']] for x in call('GET', f"/v1/appStoreVersionLocalizations/{l['id']}/{art}?limit=50")['data']}
        out[a['locale']] = d
    return out

def tauschen(version, build, von='', call=call):
    aid = call('GET', f'/v1/apps?filter[bundleId]={BUNDLE}')['data'][0]['id']
    vers = call('GET', f'/v1/apps/{aid}/appStoreVersions?filter[platform]=IOS&filter[versionString]={von or version}')['data']
    if not vers: raise SystemExit(f'❌ Version {von or version} gibt es in App Store Connect nicht.')
    vid = vers[0]['id']; a = vers[0]['attributes']; st = a.get('appVersionState') or a.get('appStoreState')
    if st not in EDITIERBAR:
        raise SystemExit(f'❌ Version {von or version} hat den Status {st} und ist gesperrt. In Prüfung: erst in App Store Connect zurückziehen. Schon freigegeben: neue Version nötig. Nichts geändert.')
    bs = call('GET', f'/v1/builds?filter[app]={aid}&filter[version]={build}&filter[preReleaseVersion.version]={version}')['data']
    b = next((x for x in bs if x['attributes']['processingState'] == 'VALID'), None)
    if not b: raise SystemExit(f'❌ Build {build} für Version {version} ist bei Apple nicht (fertig) da. Nichts geändert.')
    vorher = bestand(vid, call)
    if von and von != version:
        call('PATCH', f'/v1/appStoreVersions/{vid}', {'data': {'type': 'appStoreVersions', 'id': vid, 'attributes': {'versionString': version}}})
        print(f'✅ Versionsnummer {von} → {version}')
    call('PATCH', f'/v1/appStoreVersions/{vid}/relationships/build', {'data': {'type': 'builds', 'id': b['id']}})
    for l in call('GET', f'/v1/appStoreVersions/{vid}/appStoreVersionLocalizations')['data']:
        f = f"appstore/metadata/{l['attributes']['locale']}/release_notes.txt"
        if os.path.exists(f):
            text = open(f, encoding='utf-8').read().strip()
            call('PATCH', f"/v1/appStoreVersionLocalizations/{l['id']}", {'data': {'type': 'appStoreVersionLocalizations', 'id': l['id'], 'attributes': {'whatsNew': text}}})
            print('✅ Neuigkeiten eingetragen:', l['attributes']['locale'])
    ist = call('GET', f'/v1/appStoreVersions/{vid}/build')['data']['attributes']['version']
    if ist != build: raise SystemExit(f'❌ Bei Apple steht Build {ist} statt {build}.')
    nachher = bestand(vid, call)
    for sp, d in nachher.items(): print(f"   {sp}: {sum(map(len, d['appScreenshotSets'].values()))} Bilder, {sum(map(len, d['appPreviewSets'].values()))} Videos")
    if nachher != vorher: raise SystemExit('❌ Texte, Bilder oder Videos haben sich unerwartet geändert – bitte in App Store Connect ansehen.')
    print('✅ Übrige Texte, Bilder und Videos unverändert')
    print(f'✅ Version {version} nutzt jetzt Build {ist}. Noch nicht eingereicht: in App Store Connect auf „Zur Prüfung einreichen“ tippen.')

if __name__ == '__main__': tauschen(*(x.strip() for x in sys.argv[1:4]))
