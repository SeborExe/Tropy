import sys,json,time,urllib.request
sys.path.insert(0,'tools')
from import_osm import AGENT
from pathlib import Path
O=Path('out');O.mkdir(exist_ok=True)
for p in json.load(open('assets/data/curated.json')):
    if p['city']=='madrid' and p.get('img') and p['id'] in('c:m1','c:m2','c:m3','c:m4','c:m8','c:m9','c:m10','c:m11','c:m13','c:m14','c:m30','c:m31'):
        u=('https://thumb.wikimedia.org' if p['img'].startswith('thumb/') else 'https://upload.wikimedia.org')+'/wikipedia/commons/'+p['img']
        (O/(p['id'][2:]+'.jpg')).write_bytes(urllib.request.urlopen(urllib.request.Request(u,headers={'User-Agent':AGENT}),timeout=60).read()); time.sleep(.5)
