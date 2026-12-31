"""Zieht eine eingereichte App-Store-Version zurück, solange Apple noch nicht prüft. Nur nach ausdrücklichem Ja von Cem starten.
Der Platz in der Warteschlange geht verloren. Aufruf: python3 zurueckziehen.py <Version>"""
import sys, time
from build_tauschen import BUNDLE, EDITIERBAR, call

version = sys.argv[1]
aid = call('GET', f'/v1/apps?filter[bundleId]={BUNDLE}')['data'][0]['id']
v = call('GET', f'/v1/apps/{aid}/appStoreVersions?filter[platform]=IOS&filter[versionString]={version}')['data']
if not v or v[0]['attributes'].get('appVersionState') != 'WAITING_FOR_REVIEW': sys.exit(f"❌ {version} wartet nicht auf die Prüfung ({v and v[0]['attributes'].get('appVersionState')}). Nichts geändert.")
vid = v[0]['id']
offen = call('GET', f'/v1/reviewSubmissions?filter[app]={aid}&filter[platform]=IOS&filter[state]=WAITING_FOR_REVIEW')['data']
if len(offen) != 1: sys.exit(f'❌ {len(offen)} wartende Einreichungen statt einer. Nichts geändert.')
sid = offen[0]['id']; teile = call('GET', f'/v1/reviewSubmissions/{sid}/items?include=appStoreVersion')['data']
if [(t['relationships'].get('appStoreVersion', {}).get('data') or {}).get('id') for t in teile] != [vid]: sys.exit('❌ In der Einreichung liegt noch etwas anderes. Nichts geändert.')
call('PATCH', f'/v1/reviewSubmissions/{sid}', {'data': {'type': 'reviewSubmissions', 'id': sid, 'attributes': {'canceled': True}}})
for _ in range(20):
    time.sleep(6); st = call('GET', f'/v1/appStoreVersions/{vid}')['data']['attributes'].get('appVersionState')
    if st in EDITIERBAR: print(f'✅ {version} zurückgezogen, Status bei Apple: {st}'); break
else: sys.exit(f'❌ Zurückgezogen, aber Status noch {st}. Bitte gleich nachsehen.')
