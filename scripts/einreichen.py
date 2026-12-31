"""Reicht eine fertig vorbereitete App-Store-Version zur Prüfung ein. Nur nach ausdrücklichem Ja von Cem starten.
Prüft vorher Status, Nummer und Build. Aufruf: python3 einreichen.py <Version> <Build>"""
import sys, time
from build_tauschen import BUNDLE, EDITIERBAR, call

version, build = sys.argv[1:3]
aid = call('GET', f'/v1/apps?filter[bundleId]={BUNDLE}')['data'][0]['id']
v = call('GET', f'/v1/apps/{aid}/appStoreVersions?filter[platform]=IOS&filter[versionString]={version}')['data']
if not v or v[0]['attributes'].get('appVersionState') not in EDITIERBAR: sys.exit(f'❌ {version} fehlt oder ist nicht einreichbar. Nichts eingereicht.')
vid = v[0]['id']; ist = (call('GET', f'/v1/appStoreVersions/{vid}/build').get('data') or {}).get('attributes', {}).get('version')
if ist != build: sys.exit(f'❌ Bei Apple ist Build {ist} statt {build} gewählt. Nichts eingereicht.')
offen = call('GET', f'/v1/reviewSubmissions?filter[app]={aid}&filter[platform]=IOS&filter[state]=READY_FOR_REVIEW,WAITING_FOR_REVIEW,IN_REVIEW,UNRESOLVED_ISSUES')['data']
if any(x['attributes']['state'] != 'READY_FOR_REVIEW' for x in offen): sys.exit('❌ Es läuft schon eine Einreichung. Nichts geändert.')
if offen:
    sid = offen[0]['id']; teile = call('GET', f'/v1/reviewSubmissions/{sid}/items?include=appStoreVersion')['data']
    ids = [(t['relationships'].get('appStoreVersion', {}).get('data') or {}).get('id') for t in teile]
    if any(i != vid for i in ids): sys.exit('❌ In der offenen Einreichung liegt noch etwas anderes, bitte erst ansehen. Nichts eingereicht.')
else:
    sid = call('POST', '/v1/reviewSubmissions', {'data': {'type': 'reviewSubmissions', 'attributes': {'platform': 'IOS'}, 'relationships': {'app': {'data': {'type': 'apps', 'id': aid}}}}})['data']['id']; ids = []
if not ids:
    call('POST', '/v1/reviewSubmissionItems', {'data': {'type': 'reviewSubmissionItems', 'relationships': {
        'reviewSubmission': {'data': {'type': 'reviewSubmissions', 'id': sid}}, 'appStoreVersion': {'data': {'type': 'appStoreVersions', 'id': vid}}}}})
call('PATCH', f'/v1/reviewSubmissions/{sid}', {'data': {'type': 'reviewSubmissions', 'id': sid, 'attributes': {'submitted': True}}})
time.sleep(10)
print('✅ Eingereicht:', version, 'Build', build, '· Status bei Apple:', call('GET', f'/v1/appStoreVersions/{vid}')['data']['attributes'].get('appVersionState'))
