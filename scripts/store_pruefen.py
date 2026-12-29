"""Liest nach dem Hochladen bei Apple nach, ob Texte und Bilder der Version wirklich angekommen sind.
Ändert nichts. Aufruf: python3 store_pruefen.py <Version>"""
import base64, os, pathlib, sys, time
import jwt, requests

APP = '6848145267'
API = 'https://api.appstoreconnect.apple.com/v1'
FELDER = {'description': 'description', 'keywords': 'keywords', 'promotionalText': 'promotional_text',
          'whatsNew': 'release_notes', 'supportUrl': 'support_url', 'marketingUrl': 'marketing_url'}

key = os.environ['KEY_P8']
if 'BEGIN PRIVATE KEY' not in key:
    key = base64.b64decode(key).decode()
jetzt = int(time.time())
token = jwt.encode({'iss': os.environ['ISSUER'], 'iat': jetzt, 'exp': jetzt + 600, 'aud': 'appstoreconnect-v1'},
                   key, algorithm='ES256', headers={'kid': os.environ['KEY_ID'], 'typ': 'JWT'})


def get(pfad, **params):
    r = requests.get(f'{API}/{pfad}', params=params, headers={'Authorization': f'Bearer {token}'}, timeout=30)
    r.raise_for_status()
    return r.json()['data']


version = sys.argv[1]
fehler = 0
for v in get(f'apps/{APP}/appStoreVersions', limit=5):
    a = v['attributes']
    print(a['versionString'], a.get('appVersionState'), 'Freigabe:', a.get('releaseType'))
    if a['versionString'] != version:
        continue
    for loc in get(f"appStoreVersions/{v['id']}/appStoreVersionLocalizations"):
        sprache = loc['attributes']['locale']
        ordner = pathlib.Path('appstore/metadata') / sprache
        if not ordner.is_dir():
            print(f'  {sprache}: nicht im Repo')
            continue
        for feld, datei in FELDER.items():
            soll = (ordner / f'{datei}.txt').read_text().strip()
            ok = (loc['attributes'].get(feld) or '').strip() == soll
            fehler += not ok
            print(f"  {sprache} {feld}: {'stimmt' if ok else 'WEICHT AB'}")
        da = []
        for satz in get(f"appStoreVersionLocalizations/{loc['id']}/appScreenshotSets"):
            bilder = get(f"appScreenshotSets/{satz['id']}/appScreenshots", limit=50)
            print(f"  {sprache} {satz['attributes']['screenshotDisplayType']}: {len(bilder)} Bilder")
            namen = [b['attributes']['fileName'] for b in bilder]
            if namen != sorted(namen):
                fehler += 1
                print('    Reihenfolge stimmt nicht')
            for b in bilder:
                name, zustand = b['attributes']['fileName'], b['attributes']['assetDeliveryState']['state']
                print(f'    {name} {zustand}')
                da.append(name)
                fehler += zustand != 'COMPLETE'
        for satz in get(f"appStoreVersionLocalizations/{loc['id']}/appPreviewSets"):
            for b in get(f"appPreviewSets/{satz['id']}/appPreviews"):
                p = b['attributes']
                zustand = (p.get('videoDeliveryState') or p.get('assetDeliveryState') or {})
                bild = p.get('previewImage') or {}
                print(f"  {sprache} Video {satz['attributes']['previewType']}: {p['fileName']} {p.get('fileSize')} Byte, "
                      f"md5 {p.get('sourceFileChecksum')}, {zustand.get('state')}, Standbild {bild.get('width')}x{bild.get('height')}, "
                      f"abspielbar: {bool(p.get('videoUrl'))}, Fehler: {zustand.get('errors')}")
                fehler += zustand.get('state') != 'COMPLETE'
        soll = sorted(p.name for p in (pathlib.Path('appstore/screenshots') / sprache).glob('*.[pj][np]g'))
        if sorted(da) != soll:
            fehler += 1
            print(f'  {sprache}: Bilder weichen vom Repo ab')
    for b in get('builds', **{'filter[app]': APP, 'filter[preReleaseVersion.version]': version, 'limit': 5}):
        p = b['attributes']
        print(f"  Build {p['version']}: {p['processingState']}, abgelaufen: {p['expired']}, Verschlüsselung: {p.get('usesNonExemptEncryption')}")
    r = requests.get(f"{API}/appStoreVersions/{v['id']}/build", headers={'Authorization': f'Bearer {token}'}, timeout=30)
    gewaehlt = r.json().get('data') if r.ok else None
    print('  Ausgewählter Build:', gewaehlt['attributes']['version'] if gewaehlt else 'keiner')
    print('Ergebnis:', f'{fehler} Abweichungen' if fehler else 'alles angekommen')
    sys.exit(1 if fehler else 0)
print(f'Version {version} nicht gefunden')
sys.exit(1)
