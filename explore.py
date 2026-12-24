import sys,json,urllib.request,urllib.parse,math,os,gzip,time,collections
sys.path.insert(0,'tools')
from import_osm import request,OVERPASS,AGENT
from pathlib import Path
O=Path('out');O.mkdir(exist_ok=True);log=open(O/'log.txt','w')
def P(*a): print(*a,flush=True);print(*a,file=log,flush=True)
def get(u):
    r=urllib.request.Request(u,headers={'User-Agent':AGENT});return urllib.request.urlopen(r,timeout=60).read()
# rozmiar kafelkow, probka
cities=json.load(open('assets/data/cities.json'))
tj=json.loads(get('https://tiles.openfreemap.org/planet'));tpl=tj['tiles'][0];P(tpl,tj.get('minzoom'),tj.get('maxzoom'))
def xy(la,lo,z):
    n=2**z;r=math.radians(la);return int((lo+180)/360*n),int((1-math.asinh(math.tan(r))/math.pi)/2*n)
for c in cities:
    s,w,n,e=c['bbox'];tot=0;cnt=0;out=[]
    for z in range(0,15):
        x0,y0=xy(n,w,z);x1,y1=xy(s,e,z);k=(x1-x0+1)*(y1-y0+1);cnt+=k
        if z<11: continue
        pts=[(x,y) for x in range(x0,x1+1) for y in range(y0,y1+1)];step=max(1,len(pts)//9);sm=pts[step//2::step][:9]
        sz=[]
        for x,y in sm:
            try: sz.append(len(get(tpl.replace('{z}',str(z)).replace('{x}',str(x)).replace('{y}',str(y)))))
            except Exception as ex: P(ex)
            time.sleep(.05)
        a=sum(sz)/max(1,len(sz));tot+=a*k;out.append(f"z{z}:{k}x{a/1000:.0f}k")
    P(c['id'],cnt,'kafelkow',f"{tot/1e6:.1f} MB",' '.join(out))
# krasnale
q='[out:json][timeout:120];(nwr["tourism"="artwork"]["name"](51.04,16.90,51.19,17.17););out center tags;'
el=request(OVERPASS,{'data':q})['elements']
P(len(el),'dziel sztuki');K=collections.Counter()
for x in el:
    t=x['tags']; K[(t.get('artwork_type'),t.get('artwork_subject'),t.get('statue'))]+=1
P(K.most_common(20))
for x in el:
    t=x['tags']; P(json.dumps({k:v for k,v in t.items() if k in('name','name:en','name:pl','artwork_type','artwork_subject','description','wikidata','image','website','statue','subject','subject:wikidata','wikimedia_commons')},ensure_ascii=False))
# okladki
for name,qs in {'wroclaw':['Wrocław Rynek panorama kamienice','Wrocław Rynek kamienice 2022','Ostrów Tumski Wrocław Odra panorama','Wroclaw market square townhouses'],'madrid':['Edificio Metrópolis Gran Vía Madrid','Palacio Real Madrid','Plaza Mayor Madrid panorama','Madrid skyline Gran Via sunset']}.items():
    i=0
    for s in qs:
        r=json.loads(get('https://commons.wikimedia.org/w/api.php?'+urllib.parse.urlencode({'action':'query','format':'json','generator':'search','gsrsearch':s+' filetype:bitmap','gsrnamespace':6,'gsrlimit':8,'prop':'imageinfo','iiprop':'url|size|extmetadata','iiurlwidth':500,'iiextmetadatafilter':'LicenseShortName|Artist'})))
        for p in r.get('query',{}).get('pages',{}).values():
            f=p['imageinfo'][0]
            if f['width']<1600 or f['width']<f['height']*1.2: continue
            try:(O/f'{name}{i:02}.jpg').write_bytes(get(f['thumburl']))
            except Exception as ex: P(ex);continue
            P(name,i,p['title'],f['width'],f['height'],f['extmetadata'].get('LicenseShortName',{}).get('value'));i+=1;time.sleep(.5)
