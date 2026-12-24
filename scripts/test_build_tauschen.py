"""python3 scripts/test_build_tauschen.py – ohne Netz: tauscht nur bei bearbeitbarer Version und fertigem Build."""
from build_tauschen import tauschen

def lauf(status, zustand):
    schreib = []
    def call(m, p, body=None):
        if m == 'PATCH': schreib.append((p, body)); return {}
        if p.startswith('/v1/apps?'): return {'data': [{'id': 'A'}]}
        if '/appStoreVersions?' in p: return {'data': [{'id': 'V', 'attributes': {'appVersionState': status}}]}
        if p.startswith('/v1/builds?'): return {'data': [{'id': 'B31', 'attributes': {'processingState': zustand}}]}
        if p.endswith('Localizations'): return {'data': [{'id': 'L' + x, 'attributes': {'locale': x}} for x in ('de-DE', 'en-US')]}
        return {'data': {'attributes': {'version': '31'}}}
    try: tauschen('1.5.1', '31', call); ok = True
    except SystemExit: ok = False
    return ok, schreib

assert lauf('IN_REVIEW', 'VALID') == (False, [])
assert lauf('READY_FOR_DISTRIBUTION', 'VALID') == (False, [])
assert lauf('DEVELOPER_REJECTED', 'PROCESSING') == (False, [])
ok, s = lauf('DEVELOPER_REJECTED', 'VALID')
assert ok and [p for p, _ in s] == ['/v1/appStoreVersions/V/relationships/build', '/v1/appStoreVersionLocalizations/Lde-DE', '/v1/appStoreVersionLocalizations/Len-US']
assert s[0][1]['data']['id'] == 'B31' and all(b['data']['attributes']['whatsNew'] for _, b in s[1:])
print('ok')
