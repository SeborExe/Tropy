from ui import *
sh('shell','settings','put','global','hide_error_dialogs','1'); time.sleep(20)
sh('install','-r','build/app/outputs/flutter-apk/app-release.apk')
for p in('FINE','COARSE'): sh('shell','pm','grant','app.tropy.tropy',f'android.permission.ACCESS_{p}_LOCATION')
for p in('FINE','COARSE'): sh('shell','pm','grant','com.google.android.apps.maps',f'android.permission.ACCESS_{p}_LOCATION')
sh('shell','pm','grant','com.google.android.apps.maps','android.permission.POST_NOTIFICATIONS')
sh('shell','cmd','uimode','night','yes'); sh('logcat','-c')
sh('shell','am','start','-W','-n','app.tropy.tropy/.MainActivity'); time.sleep(12); tap('Wait',3)
for _ in range(12):
    if any('Profile' in t for t,_ in nodes()): break
    time.sleep(8)
time.sleep(5); tap('Profile',6)
for _ in range(6):
    if tap('PL',3,exact=True): back(); break
    time.sleep(6)
time.sleep(2)
for _ in range(8):
    if tap('Tokio',6): break
    swipe(75,40)
for t in('Ramen','Ikony miasta','Tarasy'):
    for _ in range(9):
        if tap(t,1): break
        swipe(75,52)
tap('Pokaż na mapie',20,(50,93)); tap('Trasa',4,nth=0); snap('01-route-empty')
tap('Wyznacz',6); snap('02-form')
geo('139.7550','35.6740',4); tap('Wyznacz',16,nth=1); snap('03-route')
swipe(85,30); snap('04-legs'); swipe(40,85)
def maps(n):
    time.sleep(15)
    for w in('SKIP','Skip','Not now','Got it','Accept'): tap(w,5)
    snap(n); time.sleep(12); snap(n+'b')
    log.write('MAPY '+sh('shell','dumpsys activity activities | grep -m3 -E "ResumedActivity|dat=http"').decode('utf8','ignore')+'\n')
    log.write('EKRAN '+' | '.join(t for t,_ in nodes() if t)[:900]+'\n'); log.flush()
    sh('shell','am','start','-n','app.tropy.tropy/.MainActivity'); time.sleep(5)
tap('Cała trasa',3); maps('05-gmaps')
tap('Tylko do',3); maps('06-gmaps-next')
swipe(85,45); snap('07-back'); tap('min',3,nth=2) ; maps('08-gmaps-leg')
out=sh('logcat','-d').decode('utf8','ignore'); open('shots/log.txt','w').write('\n'.join(l for l in out.splitlines() if re.search(r' flutter |FATAL|ANR in|START u0.*maps',l))[-9000:])
