import os, re, sqlite3, subprocess, tempfile, time, xml.etree.ElementTree as ET
from pathlib import Path

pkg='com.example.alarm_clock'
out=Path('evidence')
out.mkdir(exist_ok=True)
def run(*args):
    return subprocess.check_output(args,timeout=50).decode().strip()
def shell(*args):
    return run('adb','shell',*args)
def nodes():
    # UiAutomator may give an empty hierarchy while a window or progress is changing.
    for _ in range(5):
        try:
            shell('rm','-f','/sdcard/update.xml')
            shell('uiautomator','dump','/sdcard/update.xml')
            raw=run('adb','exec-out','cat','/sdcard/update.xml')
            root=ET.fromstring(raw)
            if root.tag=='hierarchy' and next(root.iter('node'), None) is not None:
                (out/'last-ui.xml').write_text(raw)
                items=list(root.iter('node'))
                labels=[n.get('text','') for n in items]
                if any(x.startswith(('System UI isn','Pixel Launcher isn','Launcher3 isn','战马闹钟 isn')) for x in labels):
                    tap_node(next(n for n in items if n.get('text')=='Wait'))
                    print('ANR: wait for visible window')
                    time.sleep(3)
                    continue
                return items
        except (ET.ParseError, subprocess.CalledProcessError, subprocess.TimeoutExpired):
            pass
        time.sleep(1)
    return []
def find(labels,scope=None):
    labels=tuple(x.casefold() for x in labels)
    for n in reversed(nodes()):
        if scope and n.get('package') not in scope: continue
        vals=[n.get('text',''),*n.get('content-desc','').splitlines()]
        if any(x.strip().casefold().split(', ')[0] in labels for x in vals):
            return n
    return None
def press(labels,scope=None,attempts=6):
    if isinstance(labels,str): labels=[labels]
    for _ in range(attempts):
        n=find(labels,scope)
        if n is not None:
            x,y,X,Y=map(int,re.findall(r'\d+',n.get('bounds')))
            if X>x and Y>y:
                shell('input','tap',str((x+X)//2),str((y+Y)//2))
                print('Tapped',labels,flush=True)
                time.sleep(1)
                return True
        time.sleep(.7)
    return False
def scroll_to(label, attempts=12, click=True):
    for _ in range(attempts):
        if click and press(label,[pkg],1): return True
        if not click and find([label],[pkg]) is not None: return True
        shell('input','swipe','338','995','332','760','600')
    return False
def code():
    match=re.search(r'\bversionCode=(\d+)',shell('dumpsys','package',pkg))
    return int(match.group(1)) if match else 0
def capture(label):
    (out/(label+'.png')).write_bytes(subprocess.check_output(['adb','exec-out','screencap','-p'],timeout=15))
def alarm_logs():
    return run('adb','logcat','-d','-v','epoch','BootReceiver:D','AlarmScheduler:D',
               'AlarmReceiver:D','AlarmRingingService:D','AlarmRescheduleWorker:D','*:S')

def tap_node(n):
    x,y,X,Y=map(int,re.findall(r'\d+',n.get('bounds')))
    assert X>x and Y>y, n.attrib
    shell('input','tap',str((x+X)//2),str((y+Y)//2))

def home():
    # PackageManager reports the new version before the old installer/task
    # finishes. Wait for the real app window and UI, not just am start status.
    for _ in range(5):
        shell('input','keyevent','224')
        shell('wm','dismiss-keyguard')
        shell('am','start','-W','-n',pkg+'/.MainActivity')
        time.sleep(3)
        if find(['添加闹钟'],[pkg]) is not None:
            return
        if press(['ALLOW','Allow'],['com.android.permissioncontroller','com.android.settings'],1):
            continue
        time.sleep(2)
    raise AssertionError('Application home did not reach the foreground')

def switches():
    return [n for n in nodes() if n.get('package') == pkg and
            n.get('class') == 'android.widget.Switch' and
            n.get('checked') in ('true','false')]

def visible_alarms():
    for _ in range(6):
        snapshot=nodes()
        def text_set(n):
            return [n.get('text',''),*n.get('content-desc','').splitlines()]
        package=[n for n in snapshot if n.get('package')==pkg]
        times=[n for n in package if '07:00' in text_set(n)]
        states=[n.get('checked') for n in package
                if n.get('class')=='android.widget.Switch']
        if len(times)>=2 and sorted(states)==['false','true']:
            print('Home displays both test alarms at 07:00, one enabled and one disabled.')
            return
        time.sleep(2)
    raise AssertionError(f'Two retained alarm tiles and switch states were not visible: {len(times)=} {states=}')

def add_alarm():
    assert press('添加闹钟',[pkg]), 'Could not open editor after wait'
    assert press('重复',[pkg])
    capture('repeat-options')
    if not press('每天 · 周一至周日',[pkg],1):
        assert press('一次性 · 响铃一次',[pkg])
        capture('repeat-open')
        assert press('每天 · 周一至周日',[pkg])
    assert scroll_to('保存'), 'Could not save daily alarm'

def read_alarm_rows():
    path = f'/data/user/0/{pkg}/databases/alarm_clock.db'
    with tempfile.TemporaryDirectory() as folder:
        for suffix in ('', '-wal'):
            result=subprocess.run(['adb','exec-out','cat',path+suffix],capture_output=True,timeout=30)
            if suffix and result.returncode:
                continue
            result.check_returncode()
            (Path(folder)/('alarm.db'+suffix)).write_bytes(result.stdout)
        with sqlite3.connect(Path(folder)/'alarm.db') as db:
            return db.execute('SELECT id, hour, minute, repeatType, isEnabled FROM alarms ORDER BY id').fetchall()


def pref():
    root=ET.fromstring(run('adb','exec-out','cat',f'/data/user/0/{pkg}/shared_prefs/FlutterSharedPreferences.xml'))
    return next((n.get('value') for n in root if n.get('name')=='flutter.release_update_auto_check'),None)
def button(label, tries=10):
    for _ in range(tries):
        n=find([label],[pkg])
        if n is not None:
            x,y,X,Y=map(int,re.findall(r'\d+',n.get('bounds')))
            if 100<(y+Y)/2<1070 and Y-y>25 and n.get('enabled')=='true':
                tap_node(n)
                print('tap',label)
                time.sleep(1.5)
                return
        shell('input','swipe','340','985','332','765','450')
        time.sleep(.6)
    raise AssertionError(label)
try:
    assert 'Success' in run('adb','install','-g','test.apk')
    assert code()==6016
    run('adb','root')
    run('adb','wait-for-device')
    shell('wm','size','720x1280')
    shell('wm','density','280')
    shell('settings','put','secure','immersive_mode_confirmations','confirmed')
    shell('dumpsys','deviceidle','whitelist','+'+pkg)
    shell('cmd','appops','set',pkg,'SCHEDULE_EXACT_ALARM','allow')
    time.sleep(7)
    home()
    assert press('添加闹钟',[pkg])
    assert scroll_to('保存')
    time.sleep(3)
    rows=read_alarm_rows()
    assert rows==[(1,7,0,0,1)]
    capture('old-home')
    assert press('设置',[pkg])
    button('应用更新')
    button('启动后自动检查正式版')
    print('before',code(),rows,pref())
    assert pref()=='false'
    import urllib.request as req, json
    try:
        with req.urlopen('https://api.github.com/rate_limit',timeout=15) as r:
            core=json.load(r)['resources']['core']
        remaining,reset=core['remaining'],core['reset']
        print('GitHub core quota',remaining,reset,int(time.time()))
        if remaining<3:
            delay=reset-int(time.time())+3
            if delay>0:
                shell('settings','put','system','screen_off_timeout','7200000')
                shell('svc','power','stayon','true')
                print('Waiting for API quota in seconds',delay,flush=True)
                time.sleep(delay)
                shell('input','keyevent','224')
                shell('wm','dismiss-keyguard')
    except OSError as e:
        print(type(e).__name__)
    button('检查更新')
    time.sleep(4)
    capture('offered')
    if not find(['下载 APK'],[pkg]):
        import urllib.request as req,urllib.error,json
        url='https://api.github.com/repos/JOJO-5/NonStopPony/releases/latest'
        try:
            res=req.urlopen(req.Request(url,headers={'Accept':'application/vnd.github+json','User-Agent':'NonStopPony-updater'}),timeout=15)
            print('public api',res.status,json.load(res).get('tag_name'))
        except urllib.error.HTTPError as e:
            print('public api',e.code, 'remaining',e.headers.get('x-ratelimit-remaining'),'reset',e.headers.get('x-ratelimit-reset'))
            if e.headers.get('x-ratelimit-remaining')=='0':
                delay=int(e.headers.get('x-ratelimit-reset'))-int(time.time())+3
                if 0<delay<430: time.sleep(delay)
                elif delay>=430:
                    assert 'Success' in run('adb','install','-r','candidate-x86_64.apk')
                    time.sleep(5)
                    assert code()==6017 and read_alarm_rows()==rows and pref()=='false'
                    print('Only separate sideload validated. No in-app confirmation.')
                    raise
        time.sleep(8)
        button('检查更新')
        time.sleep(6)
        capture('retry')
    button('下载 APK')
    time.sleep(7)
    capture('download')
    button('安装更新',30)
    button('打开安装授权设置')
    capture('permission')
    assert press(['Allow from this source','Allow apps from this source'],['com.android.settings'])
    time.sleep(2)
    shell('input','keyevent','4')
    time.sleep(3)
    button('安装更新')
    time.sleep(4)
    capture('confirmation')
    assert press(['Update','Install'],['com.android.packageinstaller','com.google.android.packageinstaller','com.android.permissioncontroller'])
    for _ in range(80):
        if code()==6017: break
        time.sleep(1)
    assert code()==6017
    time.sleep(6)
    path=shell('pm','path',pkg).split('package:')[1]
    installed=shell('sha256sum',path).split()[0]
    print('installed SHA-256',installed)
    assert installed==run('sha256sum','candidate-x86_64.apk').split()[0]
    print('after',code(),read_alarm_rows(),pref())
    assert pref()=='false' and rows==read_alarm_rows()
    home()
    capture('new-home')
    assert pref()=='false' and rows==read_alarm_rows()
finally:
    capture('last-screen')
    (out/'last-log.txt').write_text(alarm_logs())
