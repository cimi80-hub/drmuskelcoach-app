"""Zeigt, welche Käufe und Abos bei Apple in wie vielen Ländern angeboten werden, samt Preis in Deutschland.
Ändert nichts. Aufruf: python3 kaeufe_pruefen.py"""
import base64, os, time
import jwt, requests

APP, API = '6848145267', 'https://api.appstoreconnect.apple.com'
key = os.environ['KEY_P8']
if 'BEGIN PRIVATE KEY' not in key:
    key = base64.b64decode(key).decode()
jetzt = int(time.time())
token = jwt.encode({'iss': os.environ['ISSUER'], 'iat': jetzt, 'exp': jetzt + 600, 'aud': 'appstoreconnect-v1'},
                   key, algorithm='ES256', headers={'kid': os.environ['KEY_ID'], 'typ': 'JWT'})


def get(pfad, fehlt_ok=False, **params):
    r = requests.get(f'{API}/{pfad}', params=params, headers={'Authorization': f'Bearer {token}'}, timeout=30)
    if fehlt_ok and r.status_code == 404:
        return {'data': None}
    r.raise_for_status()
    return r.json()


def laender(pfad, art):
    v = get(pfad, fehlt_ok=True)['data']
    if not v:
        return 'keine Angabe zur Verfügbarkeit'
    l = [t['id'] for t in get(f"v1/{art}/{v['id']}/availableTerritories", limit=200)['data']]
    return f"{len(l)} Länder, Deutschland: {'ja' if 'DEU' in l else 'nein'}, neue Länder automatisch: {v['attributes'].get('availableInNewTerritories')}"


for v in get(f'v1/apps/{APP}/appStoreVersions', limit=3)['data']:
    print('Version', v['attributes']['versionString'], v['attributes'].get('appVersionState'))
for k in get(f'v1/apps/{APP}/inAppPurchasesV2', limit=50)['data']:
    a = k['attributes']
    print('Kauf', a['productId'], a['inAppPurchaseType'], a['state'], '|', laender(f"v2/inAppPurchases/{k['id']}/inAppPurchaseAvailability", 'inAppPurchaseAvailabilities'))
for g in get(f'v1/apps/{APP}/subscriptionGroups', limit=20)['data']:
    for s in get(f"v1/subscriptionGroups/{g['id']}/subscriptions", limit=50)['data']:
        a = s['attributes']
        print('Abo', a['productId'], a['subscriptionPeriod'], a['state'], '|', laender(f"v1/subscriptions/{s['id']}/subscriptionAvailability", 'subscriptionAvailabilities'))
        p = get(f"v1/subscriptions/{s['id']}/prices", **{'filter[territory]': 'DEU', 'include': 'subscriptionPricePoint', 'limit': 50})
        punkte = {i['id']: i['attributes']['customerPrice'] for i in p.get('included', [])}
        for x in p['data']:
            print('   Preis DE:', punkte.get(x['relationships']['subscriptionPricePoint']['data']['id']), 'ab', x['attributes'].get('startDate') or 'Beginn')
