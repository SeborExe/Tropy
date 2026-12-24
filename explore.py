import sys,json,urllib.request,math,gzip,time
sys.path.insert(0,'tools')
from import_osm import AGENT
from pathlib import Path
O=Path('out');O.mkdir(exist_ok=True);log=open(O/'log.txt','w')
def P(*a): print(*a,flush=True);print(*a,file=log,flush=True)
def get(u,h=False):
    r=urllib.request.urlopen(urllib.request.Request(u,headers={'User-Agent':AGENT,'Accept-Encoding':'gzip'}),timeout=60);b=r.read();return (b,dict(r.headers)) if h else b
tpl=json.loads(gzip.decompress(b) if (b:=get('https://tiles.openfreemap.org/planet'))[:2]==b'\x1f\x8b' else b)['tiles'][0]
P(tpl)
for u in ['https://tiles.openfreemap.org/planet',tpl.replace('{z}','14').replace('{x}','8023').replace('{y}','6177'),tpl.replace('20261220','20260101').replace('{z}','14').replace('{x}','8023').replace('{y}','6177'),'https://tiles.openfreemap.org/styles/liberty','https://tiles.openfreemap.org/styles/fiord']:
    try: b,h=get(u,1);P(u,len(b),json.dumps({k:v for k,v in h.items() if k.lower() in('cache-control','expires','content-encoding','etag','last-modified','content-type')}))
    except Exception as e: P(u,e)
for s in('liberty','fiord'):
    b=get('https://tiles.openfreemap.org/styles/'+s);b=gzip.decompress(b) if b[:2]==b'\x1f\x8b' else b
    (O/(s+'.json')).write_bytes(b);j=json.loads(b);P(s,json.dumps(j['sources']),j.get('glyphs'),j.get('sprite'),len(b))
def xy(la,lo,z):
    n=2**z;r=math.radians(la);return int((lo+180)/360*n),int((1-math.asinh(math.tan(r))/math.pi)/2*n)
for c in json.load(open('assets/data/cities.json')):
    s,w,n,e=c['bbox'];tot=0;out=[]
    for z in(12,13,14):
        x0,y0=xy(n,w,z);x1,y1=xy(s,e,z);pts=[(x,y) for x in range(x0,x1+1) for y in range(y0,y1+1)];step=max(1,len(pts)//25);sm=pts[step//2::step][:25]
        sz=[]
        for x,y in sm:
            sz.append(len(get(tpl.replace('{z}',str(z)).replace('{x}',str(x)).replace('{y}',str(y)))));time.sleep(.03)
        a=sum(sz)/len(sz);tot+=a*len(pts);out.append(f"z{z}:{len(pts)}x{a/1000:.0f}k={a*len(pts)/1e6:.1f}")
    P(c['id'],f"{tot/1e6:.1f} MB gz",' '.join(out))
