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
        if any(x.strip().casefold() in labels for x in vals):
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


def scenario(name,clock,daily=False):
    shell('am','force-stop',pkg)
    shell('pm','clear',pkg)
    shell('dumpsys','deviceidle','whitelist','+'+pkg)
    shell('pm','grant',pkg,'android.permission.POST_NOTIFICATIONS')
    shell('cmd','appops','set',pkg,'SCHEDULE_EXACT_ALARM','allow')
    shell('input','keyevent','224')
    shell('wm','dismiss-keyguard')
    shell('date',clock)
    time.sleep(9)
    run('adb','logcat','-c')
    home()
    if daily: add_alarm()
    else:
        assert press('添加闹钟',[pkg])
        capture(name+'-editor')
        assert scroll_to('保存')
    time.sleep(3)
    capture(name+'-saved')
    rows=read_alarm_rows()
    print(name,rows, shell('date'))
    assert len(rows)==1 and rows[0][1:]==(7,0,int(daily),1)
    shell('input','keyevent','3')
    shell('input','keyevent','223')
    time.sleep(3)
    planned=[x for x in alarm_logs().splitlines() if 'Scheduled alarmId=' in x]
    print('plans:',planned)
    if name=='evening':
        assert any('plannedEpochMillis=1797231600000 mode=exact' in line for line in planned)
        run('adb','logcat','-c')
        assert 'Success' in run('adb','install','-r','test.apk')
        time.sleep(8)
        print('restored:',alarm_logs()[-1300:])
        assert 'plannedEpochMillis=1797231600000 mode=exact' in alarm_logs()
        assert read_alarm_rows()==rows

    dump=shell('dumpsys','alarm')
    (out/(name+'-alarms.txt')).write_text('\n'.join(x for x in dump.splitlines() if pkg in x))
    power=shell('dumpsys','power')
    print([line for line in power.splitlines() if 'mWakefulness=' in line])
    assert re.search(r'mWakefulness=(Asleep|Dozing)',power)
    assert any('plannedEpochMillis=1797231600000 mode=exact' in line for line in planned)
    if planned:
        shell('date','121406592026.48')
        for _ in range(25):
            if 'Player started' in alarm_logs(): break
            time.sleep(1)
        capture(name+'-due')
    print(name,alarm_logs()[-1800:])
    (out/(name+'.txt')).write_text(alarm_logs())
    assert 'Alarm fired! alarmId=1 plannedEpochMillis=1797231600000' in alarm_logs()
    assert 'Player started alarmId=1' in alarm_logs()
    shell('input','keyevent','224')
    shell('wm','dismiss-keyguard')
    time.sleep(9)
    capture('ringing')
    if not press('关闭闹钟',[pkg],6):
        shell('input','tap','360','955')
    time.sleep(5)
    capture('closed')
    print('after',read_alarm_rows(),alarm_logs()[-1600:])
    assert 'Stopping alarm ringing' in alarm_logs()
    assert read_alarm_rows()==[(1,7,0,int(daily),int(daily))]
    assert ('plannedEpochMillis=1797318000000' in alarm_logs())==daily
    return True

try:
    assert 'Success' in run('adb','install','-g','test.apk')
    print('versionCode',code())
    run('adb','root')
    run('adb','wait-for-device')
    shell('wm','size','720x1280')
    shell('wm','density','280')
    shell('settings','put','secure','immersive_mode_confirmations','confirmed')
    shell('settings','put','global','auto_time','0')
    shell('settings','put','global','auto_time_zone','0')
    shell('setprop','persist.sys.timezone','UTC')
    shell('settings','put','secure','accessibility_display_inversion_enabled','0')
    shell('settings','put','global','window_animation_scale','0')
    time.sleep(8)
    name=os.environ['SCENARIO']
    assert scenario(name,'121322002026.00',name=='repeat')
finally:
    capture('last-screen')
    (out/'last-log.txt').write_text(alarm_logs())
