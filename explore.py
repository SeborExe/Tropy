import sys,json
sys.path.insert(0,'tools')
from import_osm import request,OVERPASS,ROOT
import photos
from pathlib import Path
import shutil
O=Path('out');O.mkdir(exist_ok=True);log=open(O/'log.txt','w')
def P(*a): print(*a,flush=True);print(*a,file=log,flush=True)
cities=[c for c in json.load(open('assets/data/cities.json')) if c['id'] in('wroclaw','madrid')]
photos.heroes(cities)
for f in('wroclaw.jpg','madrid.jpg','credits.json'): shutil.copy('assets/photos/'+f,O/f)
for q in ['nwr["name"~"Miś"]["amenity"](51.09,17.0,51.13,17.07);','nwr["name"~"Anonimow"](51.09,17.0,51.13,17.07);','nwr["name"~"[Nn]eon"](51.10,17.01,51.12,17.05);','nwr["name"~"Zajezdnia"](51.08,16.96,51.11,17.02);','nwr["name"~"Browar Stu"](51.1,17.0,51.15,17.1);']:
    for e in request(OVERPASS,{'data':f'[out:json][timeout:60];({q});out center tags;'})['elements']:
        t=e['tags'];c=e.get('center',e);P(q[:30],t.get('name'),{k:v for k,v in t.items() if k in('amenity','tourism','addr:street','addr:housenumber','shop','opening_hours')},c['lat'],c['lon'])
