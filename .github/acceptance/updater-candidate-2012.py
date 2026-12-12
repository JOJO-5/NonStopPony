import re, sqlite3, subprocess, tempfile, time, xml.etree.ElementTree as ET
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
                return list(root.iter('node'))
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
        if find(['添加闹钟'],[pkg]) is not None:
            return
        if press(['ALLOW','Allow'],['com.android.permissioncontroller'],1):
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
    assert press('一次性 · 响铃一次',[pkg])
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

def main():
    assert 'Success' in run('adb','install','-g','apk/baseline-x86_64.apk')
    assert code()==6011
    run('adb','root')
    run('adb','wait-for-device')
    shell('wm','size','720x1280')
    shell('wm','density','280')
    # Skip Android's one-time immersive-mode coaching on this test device.
    shell('settings','put','secure','immersive_mode_confirmations','confirmed')
    shell('dumpsys','deviceidle','whitelist','+'+pkg)
    shell('cmd','appops','set',pkg,'SCHEDULE_EXACT_ALARM','allow')
    shell('settings','put','global','auto_time','0')
    shell('settings','put','global','auto_time_zone','0')
    shell('setprop','persist.sys.timezone','UTC')
    home()
    shell('date','121406542026.00')
    add_alarm()
    add_alarm()
    sw=switches()
    assert len(sw)==2, f'Expected two visible switches, saw {len(sw)}'
    tap_node(sw[-1])
    time.sleep(2)
    visible_alarms()
    capture('01-official-2.0.9')
    baseline=read_alarm_rows()
    assert len(baseline)==2 and {tuple(x[1:3]) for x in baseline}=={(7,0)}
    assert sorted(row[-1] for row in baseline)==[0,1]
    active=next(row[0] for row in baseline if row[-1])
    inactive=next(row[0] for row in baseline if not row[-1])
    target=1797231600
    assert target-int(shell('date','+%s'))>45, 'Expected time to install before 07:00'
    shell('input','keyevent','3')
    shell('input','keyevent','223')
    for _ in range(16):
        power=shell('dumpsys','power')
        if re.search(r'mWakefulness=(?:Asleep|Dozing)\b',power):
            break
        time.sleep(.5)
    else:
        (out/'power-state.txt').write_text(power)
        raise AssertionError('Screen did not enter an asleep/dozing state')
    (out/'power-state.txt').write_text('\n'.join(
        line for line in power.splitlines() if 'mWakefulness=' in line or 'Display Power:' in line))

    run('adb','logcat','-c')
    assert 'Success' in run('adb','install','-r','apk/candidate-x86_64.apk')
    assert code()==6012
    assert read_alarm_rows()==baseline, 'Records changed immediately after replacement'
    print('Same-signature replacement completed. Candidate has not been manually opened.')
    # Advance the isolated device to just before due time. No alarm broadcast
    # is sent by the harness and the emulator still waits for its real deadline.
    assert target-int(shell('date','+%s'))>30
    for _ in range(20):
        if f'Scheduled alarmId={active} plannedEpochMillis={target*1000} mode=exact' in alarm_logs():
            break
        time.sleep(2)
    else:
        raise AssertionError('No exact alarm was restored before opening candidate')
    shell('date','121406592026.50')
    deadline=time.monotonic()+36
    while time.monotonic()<deadline:
        log=alarm_logs()
        if f'Player started alarmId={active}' in log:
            break
        time.sleep(1)
    else:
        raise AssertionError('The enabled alarm did not reach the player')
    fired=re.findall(r'(\d+\.\d+)\s+\d+\s+\d+\s+D AlarmReceiver\s*:\s*Alarm fired! alarmId=(\d+) plannedEpochMillis=(\d+)',log)
    actual=[float(t) for t,i,p in fired if int(i)==active and int(p)==target*1000]
    assert len(actual)==1 and 0<=actual[0]-target<15, actual
    assert not any(int(i)==inactive for _,i,_ in fired), fired
    assert read_alarm_rows()==baseline
    capture('02-ring-before-open')
    print(f'Locked screen: alarm dispatched after {actual[0]-target:.3f}s, player started, disabled alarm stayed silent.')
    # Let the ring activity close through its ordinary UI.
    shell('input','keyevent','224')
    shell('wm','dismiss-keyguard')
    # The clock animates continuously and UiAutomator waits for idle. Use
    # the visible close control located from the prior 720x1280 captures.
    time.sleep(2)
    capture('03-ringing-controls')
    shell('input','tap','450','1075')
    time.sleep(3)
    capture('03-after-ring-close')
    home()
    visible_alarms()
    assert read_alarm_rows()==baseline
    tomorrow=(target + 86400)*1000
    assert f'Scheduled alarmId={active} plannedEpochMillis={tomorrow} mode=exact' in alarm_logs()
    capture('04-retained-home')
    assert press('设置',[pkg])
    assert scroll_to('检查更新')
    assert press('当前已是最新正式版',[pkg],15), 'Production check did not return current/latest'
    assert find(['下载 APK'],[pkg]) is None
    capture('05-production-check')
    print('Production candidate checked GitHub and declined the older official release.')

if __name__=='__main__':
    try:
        main()
    finally:
        try:
            capture('finally')
            (out/'alarm-upgrade-log.txt').write_text(alarm_logs())
            (out/'activity-log.txt').write_text(run('adb','logcat','-d','-v','threadtime','flutter:I','AndroidRuntime:E','ActivityTaskManager:I','*:S'))
        except (OSError,subprocess.SubprocessError) as error:
            (out/'adb-failure.txt').write_text(str(error))
