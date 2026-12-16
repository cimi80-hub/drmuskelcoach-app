#!/usr/bin/env python3
"""Richtet über die App-Store-Connect-API ein: Preis 0 €, Verfügbarkeit (alle Länder),
neuesten verarbeiteten Build an Version hängen, Prüfer-Hinweis. Reicht NICHT zur Prüfung ein."""
import os, sys, time, json, base64, urllib.request, urllib.error
import jwt  # PyJWT

KEY_ID = os.environ['KEY_ID']; ISSUER = os.environ['ISSUER']; P8 = os.environ['KEY_P8']
if 'BEGIN PRIVATE KEY' not in P8: P8 = base64.b64decode(P8).decode()
BUNDLE = 'com.drmuskelcoach.app'
NOTES = open('appstore/metadata/review_information/notes.txt').read().strip()
API = 'https://api.appstoreconnect.apple.com'

def tok():
    now = int(time.time())
    return jwt.encode({'iss': ISSUER, 'iat': now, 'exp': now + 1100, 'aud': 'appstoreconnect-v1'}, P8, algorithm='ES256', headers={'kid': KEY_ID, 'typ': 'JWT'})

def call(method, path, body=None, ok_fail=False):
    url = path if path.startswith('http') else API + path
    rq = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body else None,
                                headers={'Authorization': 'Bearer ' + tok(), 'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(rq, timeout=60) as r:
            t = r.read(); return json.loads(t) if t else {}
    except urllib.error.HTTPError as e:
        msg = e.read().decode()[:1500]
        print(f'  ⚠️ {method} {path} → {e.code}: {msg}')
        if ok_fail: return None
        raise SystemExit(1)

def all_pages(path):
    out = []; nxt = path
    while nxt:
        j = call('GET', nxt); out += j.get('data', []); nxt = (j.get('links') or {}).get('next')
    return out

results = {}
app = call('GET', f'/v1/apps?filter[bundleId]={BUNDLE}')['data'][0]; AID = app['id']
print('App:', app['attributes']['name'], AID)

# 1) Preis 0 (Basis-Land Deutschland)
pp = call('GET', f'/v1/apps/{AID}/appPricePoints?filter[territory]=DEU&limit=200')['data']
free = [p for p in pp if float(p['attributes'].get('customerPrice') or 0) == 0]
if free:
    r = call('POST', '/v1/appPriceSchedules', {
        'data': {'type': 'appPriceSchedules', 'relationships': {
            'app': {'data': {'type': 'apps', 'id': AID}},
            'baseTerritory': {'data': {'type': 'territories', 'id': 'DEU'}},
            'manualPrices': {'data': [{'type': 'appPrices', 'id': '${p0}'}]}}},
        'included': [{'type': 'appPrices', 'id': '${p0}', 'attributes': {'startDate': None},
                      'relationships': {'appPricePoint': {'data': {'type': 'appPricePoints', 'id': free[0]['id']}}}}]}, ok_fail=True)
    results['Preis 0 €'] = r is not None
else:
    results['Preis 0 €'] = False; print('  kein 0-€-Preispunkt gefunden')

# 2) Verfügbarkeit: alle Länder
terr = all_pages('/v1/territories?limit=200')
inc = [{'type': 'territoryAvailabilities', 'id': f'${{t{i}}}', 'attributes': {'available': True},
        'relationships': {'territory': {'data': {'type': 'territories', 'id': t['id']}}}} for i, t in enumerate(terr)]
r = call('POST', '/v2/appAvailabilities', {
    'data': {'type': 'appAvailabilities', 'attributes': {'availableInNewTerritories': True},
             'relationships': {'app': {'data': {'type': 'apps', 'id': AID}},
                               'territoryAvailabilities': {'data': [{'type': x['type'], 'id': x['id']} for x in inc]}}},
    'included': inc}, ok_fail=True)
results[f'Verfügbar in {len(terr)} Ländern'] = r is not None

# 3) Version + Build
vers = call('GET', f'/v1/apps/{AID}/appStoreVersions?filter[platform]=IOS&limit=10')['data']
ver = next((v for v in vers if v['attributes']['appStoreState'] in ('PREPARE_FOR_SUBMISSION', 'DEVELOPER_REJECTED', 'REJECTED', 'METADATA_REJECTED')), None)
if not ver: print('  keine bearbeitbare Version'); results['Build ausgewählt'] = False
else:
    VID = ver['id']; print('Version:', ver['attributes']['versionString'], ver['attributes']['appStoreState'])
    builds = call('GET', f'/v1/builds?filter[app]={AID}&sort=-uploadedDate&limit=5')['data']
    b = next((x for x in builds if x['attributes']['processingState'] == 'VALID'), None)
    if b:
        print('Build:', b['attributes']['version'], b['attributes']['processingState'])
        r = call('PATCH', f'/v1/appStoreVersions/{VID}/relationships/build', {'data': {'type': 'builds', 'id': b['id']}}, ok_fail=True)
        results['Build ' + b['attributes']['version'] + ' ausgewählt'] = r is not None
    else:
        results['Build ausgewählt (noch in Verarbeitung)'] = False
    # 4) Prüfer-Hinweis
    rd = call('GET', f'/v1/appStoreVersions/{VID}/appStoreReviewDetail', ok_fail=True)
    attrs = {'notes': NOTES, 'demoAccountRequired': True}
    if rd and rd.get('data'):
        r = call('PATCH', f"/v1/appStoreReviewDetails/{rd['data']['id']}", {'data': {'type': 'appStoreReviewDetails', 'id': rd['data']['id'], 'attributes': attrs}}, ok_fail=True)
    else:
        r = call('POST', '/v1/appStoreReviewDetails', {'data': {'type': 'appStoreReviewDetails', 'attributes': attrs,
                 'relationships': {'appStoreVersion': {'data': {'type': 'appStoreVersions', 'id': VID}}}}}, ok_fail=True)
    results['Prüfer-Hinweis eingetragen'] = r is not None

print('\n### Ergebnis')
lines = [('✅ ' if v else '❌ ') + k for k, v in results.items()]
print('\n'.join(lines))
with open(os.environ.get('GITHUB_STEP_SUMMARY', '/dev/null'), 'a') as f: f.write('### App Store Connect\n' + '\n'.join('- ' + l for l in lines) + '\n')
