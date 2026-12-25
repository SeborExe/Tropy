import subprocess, sys, re, time, os
def sh(*a): return subprocess.run(['adb',*a],capture_output=True).stdout
W,H=map(int,re.findall(rb'(\d+)x(\d+)',sh('shell','wm','size'))[-1])
log=open('shots/steps.txt','a')
def nodes():
    for _ in range(3):
        sh('shell','uiautomator','dump','/sdcard/u.xml'); x=sh('exec-out','cat','/sdcard/u.xml').decode('utf8','ignore')
        r=[(m[1] or m[2],tuple(map(int,m.groups()[2:]))) for m in re.finditer(r'<node [^>]*?text="([^"]*)"[^>]*?content-desc="([^"]*)"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',x)]
        if any(t for t,_ in r): return r
        time.sleep(1)
    return []
def snap(n): open(f'shots/{n}.png','wb').write(sh('exec-out','screencap','-p'))
def tap(text,wait=3,fallback=None,nth=0,exact=False):
    hit=[b for t,b in nodes() if (t.strip()==text if exact else text in t) and b[2]>b[0]]
    if len(hit)>nth: b=hit[nth]; x,y=(b[0]+b[2])//2,(b[1]+b[3])//2; how='ok'
    elif fallback: x,y=W*fallback[0]//100,H*fallback[1]//100; how='fallback'
    else: log.write(f'BRAK {text}\n'); log.flush(); return False
    sh('shell','input','tap',str(x),str(y)); log.write(f'{how} {text} {x},{y}\n'); log.flush(); time.sleep(wait); return True
def swipe(a,b): sh('shell','input','swipe',str(W//2),str(H*a//100),str(W//2),str(H*b//100),'400'); time.sleep(2)
def back(): sh('shell','input','keyevent','4'); time.sleep(2)
def geo(lng='139.7005',lat='35.6595',n=8):
    for _ in range(n): sh('emu','geo','fix',lng,lat); time.sleep(1)
def field(value, fb):
    """Wpisuje tekst w pierwsze pole na ekranie i chowa klawiaturę."""
    sh('shell','uiautomator','dump','/sdcard/u.xml'); x=sh('exec-out','cat','/sdcard/u.xml').decode('utf8','ignore')
    m=re.search(r'<node [^>]*class="android.widget.EditText"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',x)
    a,b,c,d=map(int,m.groups()) if m else (0,0,0,0)
    X,Y=((a+c)//2,(b+d)//2) if m else (W*fb[0]//100,H*fb[1]//100)
    log.write(f'pole {bool(m)} {X},{Y}\n'); log.flush()
    sh('shell','input','tap',str(X),str(Y)); time.sleep(2)
    for _ in range(8): sh('shell','input','keyevent','67')
    sh('shell','input','text',value); time.sleep(2)
def hide():
    if b'mInputShown=true' in sh('shell','dumpsys','input_method'): log.write('klawiatura\n'); back()
