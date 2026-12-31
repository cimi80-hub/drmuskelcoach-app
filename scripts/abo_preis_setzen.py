"""Setzt den Preis eines Abos in allen Ländern: Euro-Preis für Deutschland, überall sonst Apples passender Landespreis.
Ohne ANWENDEN=true wird nur verglichen. Es werden nur Preise gesenkt, nie erhöht (Erhöhungen bräuchten Hinweise an Abonnenten)."""
import os, sys, time, datetime, base64, jwt, requests
APP = '6848145267'; ABO = os.environ.get('ABO') or 'com.drmuskelcoach.app.sub.month'
NEU = float(os.environ['PREIS'].replace(',', '.')); ANWENDEN = os.environ.get('ANWENDEN') == 'true'
key = os.environ['KEY_P8']
if 'BEGIN PRIVATE KEY' not in key: key = base64.b64decode(key).decode()
B = 'https://api.appstoreconnect.apple.com'
tok = jwt.encode({'iss': os.environ['ISSUER'], 'iat': int(time.time()), 'exp': int(time.time()) + 1100, 'aud': 'appstoreconnect-v1'}, key, algorithm='ES256', headers={'kid': os.environ['KEY_ID'], 'typ': 'JWT'})
S = requests.Session(); S.headers['Authorization'] = 'Bearer ' + tok


def hole(url, **p):
    """Alle Seiten: (data, included)"""
    d, i, url = [], [], B + url
    while url:
        r = S.get(url, params=p, timeout=30)
        if not r.ok: sys.exit(f'FEHLER {r.status_code} {url.split("?")[0]} {r.text[:500]}')
        j = r.json(); x = j['data']; d += x if isinstance(x, list) else [x]; i += j.get('included', [])
        url, p = j.get('links', {}).get('next'), None
    return d, i


def land(o): return o['relationships']['territory']['data']['id']


def preise(sid):
    """Land -> (heute gültiger Preis, Preispunkt) und Liste geplanter Änderungen"""
    d, inc = hole(f'/v1/subscriptions/{sid}/prices', include='subscriptionPricePoint,territory', limit=200)
    pt = {x['id']: x['attributes']['customerPrice'] for x in inc if x['type'] == 'subscriptionPricePoints'}
    heute, jetzt, plan = datetime.date.today().isoformat(), {}, []
    for x in sorted(d, key=lambda x: x['attributes'].get('startDate') or ''):
        ab = x['attributes'].get('startDate') or ''; pp = x['relationships']['subscriptionPricePoint']['data']['id']
        if ab > heute: plan.append((land(x), ab, pt.get(pp)))
        else: jetzt[land(x)] = (float(pt[pp]), pp)
    return jetzt, plan


def gleich(pid):
    d, _ = hole(f'/v1/subscriptionPricePoints/{pid}/equalizations', include='territory', limit=200)
    return {land(x): x for x in d}


sid = next(s['id'] for g in hole(f'/v1/apps/{APP}/subscriptionGroups')[0] for s in hole(f"/v1/subscriptionGroups/{g['id']}/subscriptions")[0] if s['attributes']['productId'] == ABO)
de = {float(x['attributes']['customerPrice']): x for x in hole(f'/v1/subscriptions/{sid}/pricePoints', **{'filter[territory]': 'DEU', 'include': 'territory', 'limit': 200})[0]}
if NEU not in de: sys.exit(f'Apple bietet {NEU} € nicht an')
jetzt, plan = preise(sid)
ziel = gleich(de[NEU]['id']); ziel['DEU'] = de[NEU]
alt = gleich(jetzt['DEU'][1]); alt['DEU'] = de[jetzt['DEU'][0]]
print('ABO', ABO, '· Länder mit Preis:', len(jetzt), '· Zielpreise:', len(ziel), '· schon geplant:', plan)
print('Länder, die heute NICHT Apples Landespreis zu', jetzt['DEU'][0], '€ haben:', {t: (p, alt[t]['attributes']['customerPrice'] if t in alt else None) for t, (p, _) in jetzt.items() if t not in alt or float(alt[t]['attributes']['customerPrice']) != p})
aend = {t: ziel[t] for t, (p, _) in jetzt.items() if t in ziel and float(ziel[t]['attributes']['customerPrice']) < p}
print('SENKEN:', len(aend), '· bleibt:', {t: p for t, (p, _) in jetzt.items() if t not in aend})
print('BEISPIELE', {t: (jetzt[t][0], ziel[t]['attributes']['customerPrice']) for t in ('DEU', 'AUT', 'CHE', 'USA', 'GBR', 'TUR', 'POL', 'FRA') if t in jetzt and t in ziel})
if not ANWENDEN: sys.exit(0)
if plan: sys.exit('Es ist schon eine Preisänderung geplant – bitte erst ansehen.')
def setze(t, ab):
    return S.post(B + '/v1/subscriptionPrices', timeout=30, json={'data': {'type': 'subscriptionPrices', 'attributes': {'startDate': ab}, 'relationships': {
        'subscription': {'data': {'type': 'subscriptions', 'id': sid}}, 'territory': {'data': {'type': 'territories', 'id': t}},
        'subscriptionPricePoint': {'data': {'type': 'subscriptionPricePoints', 'id': aend[t]['id']}}}}})


# Deutschland zuerst, so früh wie Apple es erlaubt: klappt es dort nicht, wird nirgends etwas geändert
heute = datetime.date.today()
for ab in [(heute + datetime.timedelta(days=n)).isoformat() for n in (0, 1, 2)]:
    r = setze('DEU', ab); print('DEU ab', ab, r.status_code, '' if r.ok else r.text[:400])
    if r.ok: break
else: sys.exit('Abgebrochen, nichts geändert')
fehl = 0
for t in sorted(set(aend) - {'DEU'}):
    r = setze(t, ab)
    if not r.ok:
        fehl += 1; print('FEHLER', t, r.status_code, r.text[:400])
        if fehl > 3: sys.exit('Abgebrochen')
jetzt, plan = preise(sid)
soll = {t: float(x['attributes']['customerPrice']) for t, x in aend.items()}
gilt = [t for t in soll if jetzt[t][0] == soll[t]]; geplant = [t for t, d, p in plan if t in soll and d == ab and float(p) == soll[t]]
fehlt = sorted(set(soll) - set(gilt) - set(geplant))
print('NACHGELESEN: gilt schon', len(gilt), '· geplant ab', ab, len(geplant), '· fehlt:', fehlt)
sys.exit(1 if fehl or fehlt else 0)
