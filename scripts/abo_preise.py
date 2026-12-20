"""Zeigt die Abo-Einstellungen (Preise Deutschland, Gratis-Test) aus App Store Connect – nur lesen."""
import os, time, jwt, requests, base64
APP='6848145267'; key=os.environ['KEY_P8']
if 'BEGIN PRIVATE KEY' not in key: key=base64.b64decode(key).decode()
tok=jwt.encode({'iss':os.environ['ISSUER'],'iat':int(time.time()),'exp':int(time.time())+600,'aud':'appstoreconnect-v1'},key,algorithm='ES256',headers={'kid':os.environ['KEY_ID'],'typ':'JWT'})
H={'Authorization':'Bearer '+tok}; B='https://api.appstoreconnect.apple.com'
g=lambda u,**p: requests.get(B+u,params=p,headers=H,timeout=30).json()
for grp in g(f'/v1/apps/{APP}/subscriptionGroups').get('data',[]):
  print('GRUPPE',grp['attributes'].get('referenceName'))
  for s in g(f"/v1/subscriptionGroups/{grp['id']}/subscriptions").get('data',[]):
    a=s['attributes']; print('ABO',a.get('productId'),a.get('name'),a.get('subscriptionPeriod'),a.get('state'))
    pr=g(f"/v1/subscriptions/{s['id']}/prices",**{'filter[territory]':'DEU','include':'subscriptionPricePoint','limit':5})
    pts={i['id']:i['attributes'] for i in pr.get('included',[]) if i['type']=='subscriptionPricePoints'}
    for p in pr.get('data',[]):
      pp=p['relationships']['subscriptionPricePoint']['data']['id']; print('  PREIS DE',pts.get(pp,{}).get('customerPrice'),'ab',p['attributes'].get('startDate'))
    io=g(f"/v1/subscriptions/{s['id']}/introductoryOffers",limit=50)
    seen=set()
    for o in io.get('data',[]):
      a2=o['attributes']; k=(a2.get('offerMode'),a2.get('duration'),a2.get('numberOfPeriods'))
      if k in seen: continue
      seen.add(k); print('  EINSTIEG',a2.get('offerMode'),a2.get('duration'),a2.get('numberOfPeriods'),'Länder:',sum(1 for x in io['data'] if (x['attributes'].get('offerMode'),x['attributes'].get('duration'),x['attributes'].get('numberOfPeriods'))==k))
    if not io.get('data'): print('  EINSTIEG: keiner')
