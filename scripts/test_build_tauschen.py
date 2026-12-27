"""python3 scripts/test_build_tauschen.py – ohne Netz: tauscht nur bei bearbeitbarer Version und fertigem Build."""
from build_tauschen import tauschen

def lauf(status, zustand, von='', bilder=lambda n: [{'id': 'P1'}]):
    schreib = []
    def call(m, p, body=None):
        if m == 'PATCH': schreib.append((p, body)); return {}
        if p.endswith('Sets?limit=50'): return {'data': [{'id': 'S'}]}
        if p.endswith('appScreenshots?limit=50') or p.endswith('appPreviews?limit=50'): return {'data': bilder(len(schreib))}
        if p.startswith('/v1/apps?'): return {'data': [{'id': 'A'}]}
        if '/appStoreVersions?' in p: return {'data': [{'id': 'V', 'attributes': {'appVersionState': status}}]}
        if p.startswith('/v1/builds?'): return {'data': [{'id': 'B31', 'attributes': {'processingState': zustand}}]}
        if p.endswith('Localizations'): return {'data': [{'id': 'L' + x, 'attributes': {'locale': x}} for x in ('de-DE', 'en-US')]}
        return {'data': {'attributes': {'version': '31'}}}
    try: tauschen('1.5.2', '31', von, call); ok = True
    except SystemExit: ok = False
    return ok, schreib

assert lauf('IN_REVIEW', 'VALID') == (False, [])
assert lauf('READY_FOR_DISTRIBUTION', 'VALID') == (False, [])
assert lauf('DEVELOPER_REJECTED', 'PROCESSING') == (False, [])
ok, s = lauf('DEVELOPER_REJECTED', 'VALID')
assert ok and [p for p, _ in s] == ['/v1/appStoreVersions/V/relationships/build', '/v1/appStoreVersionLocalizations/Lde-DE', '/v1/appStoreVersionLocalizations/Len-US']
assert s[0][1]['data']['id'] == 'B31' and all(b['data']['attributes']['whatsNew'] for _, b in s[1:])
ok, s = lauf('DEVELOPER_REJECTED', 'VALID', '1.5.1')
assert ok and s[0] == ('/v1/appStoreVersions/V', {'data': {'type': 'appStoreVersions', 'id': 'V', 'attributes': {'versionString': '1.5.2'}}}) and len(s) == 4
assert lauf('IN_REVIEW', 'VALID', '1.5.1') == (False, []) and lauf('DEVELOPER_REJECTED', 'PROCESSING', '1.5.1') == (False, [])
assert not lauf('DEVELOPER_REJECTED', 'VALID', '1.5.1', lambda n: [] if n else [{'id': 'P1'}])[0]
print('ok')
