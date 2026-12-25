"""Znajomi po drugiej stronie: oceniają miejsca i dołączają do podróży."""
import json, os, time, urllib.request, uuid
URL, KEY = os.environ['API_URL'], os.environ['PUB']
def post(path, body, token=None):
    r = urllib.request.Request(URL + path, json.dumps(body).encode(), {'apikey': KEY, 'Authorization': f'Bearer {token or KEY}', 'Content-Type': 'application/json'})
    t = urllib.request.urlopen(r).read(); return json.loads(t) if t else None
class Friend:
    def __init__(s, nick):
        r = post('/auth/v1/signup', {'data': {}}); s.t, s.id = r['access_token'], r['user']['id']; s.rpc('save_profile', p_nick=nick, p_terms=True)
    def rpc(s, fn, **p): return post('/rest/v1/rpc/' + fn, p, s.t)
    def rate(s, place, stars, body='', tags=()): s.rpc('save_review', p_place=place, p_city='warsaw', p_stars=stars, p_body=body, p_tags=list(tags))
    def send(s, file):
        name = f'{s.id}/{uuid.uuid4()}'
        for end in ('', '_s'):
            r = urllib.request.Request(f'{URL}/storage/v1/object/review-photos/{name}{end}.jpg', open(file, 'rb').read(), {'apikey': KEY, 'Authorization': f'Bearer {s.t}', 'Content-Type': 'image/jpeg'})
            urllib.request.urlopen(r).read()
        return name + '.jpg'
def seed():
    a, b, c = Friend('Ania'), Friend('Kuba_w_drodze'), Friend('Marta')
    a.rate('c:w3', 5, 'Najlepiej wjechać tuż przed zachodem słońca. Bilet kupcie przez internet, kolejka do kasy bywa długa.', ['must', 'photo', 'queue'])
    b.rate('c:w3', 4, 'Świetny widok, ale na tarasie jest tłoczno.', ['crowded', 'photo'])
    b.rpc('save_review', p_place='c:w3', p_city='warsaw', p_stars=4, p_body='Świetny widok, ale na tarasie jest tłoczno.', p_tags=['crowded', 'photo'], p_photos=[b.send('assets/photos/warsaw.jpg'), b.send('assets/photos/paris.jpg')])
    c.rate('c:w3', 5, '', ['must'])
    a.rate('c:w12', 3, 'Sporo turystów.', ['crowded', 'pricey'])
    return a
