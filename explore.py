import sys,json,urllib.request,urllib.parse,time
sys.path.insert(0,'tools')
from import_osm import AGENT
from pathlib import Path
O=Path('out');O.mkdir(exist_ok=True);log=open(O/'log.txt','w')
def P(*a): print(*a,flush=True);print(*a,file=log,flush=True)
def get(u): return urllib.request.urlopen(urllib.request.Request(u,headers={'User-Agent':AGENT}),timeout=60).read()
for name,qs in {'wroclaw':['Wrocław Rynek','Wroclaw market square','Wrocław Rynek kamienice','Ostrów Tumski Wrocław','Wroclaw old town aerial','Wrocław Stary Ratusz'],'madrid':['Edificio Metrópolis Madrid','Gran Vía Madrid','Plaza Mayor Madrid','Madrid skyline','Palacio de Cibeles Madrid','Templo de Debod']}.items():
    i=0;seen=set()
    for s in qs:
        r=json.loads(get('https://commons.wikimedia.org/w/api.php?'+urllib.parse.urlencode({'action':'query','format':'json','generator':'search','gsrsearch':s,'gsrnamespace':6,'gsrlimit':25,'prop':'imageinfo','iiprop':'url|size|extmetadata','iiurlwidth':500,'iiextmetadatafilter':'LicenseShortName|Artist'})))
        k=0
        for p in sorted(r.get('query',{}).get('pages',{}).values(),key=lambda p:p['index']):
            f=p['imageinfo'][0]
            if p['title'] in seen or not p['title'].lower().endswith(('jpg','jpeg')) or f['width']<1600 or not 1.25<f['width']/f['height']<2.4 or k>5: continue
            seen.add(p['title'])
            try:(O/f'{name}{i:02}.jpg').write_bytes(get(f['thumburl']))
            except Exception as ex: P(ex);continue
            P(name,i,p['title'],f['width'],f['height'],f['extmetadata'].get('LicenseShortName',{}).get('value'));i+=1;k+=1;time.sleep(.5)
