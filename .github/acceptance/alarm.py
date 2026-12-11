import re, subprocess, time, xml.etree.ElementTree as ET
from pathlib import Path
from datetime import datetime, timezone
pkg = 'com.example.alarm_clock'
out = Path('evidence')
out.mkdir(exist_ok=True)
def run(*args):
    return subprocess.check_output(args, timeout=30).decode().strip()
def shell(*args):
    return run('adb','shell',*args)
def tree():
    shell('rm','-f','/sdcard/window.xml')
    shell('uiautomator','dump','/sdcard/window.xml')
    return ET.fromstring(run('adb','exec-out','cat','/sdcard/window.xml'))
def tap(label, retries=6):
    for _ in range(retries):
        try:
            root = tree()
            nodes=list(root.iter('node'))
            (out/'last-ui.xml').write_bytes(ET.tostring(root, encoding='utf-8'))
            if _ == 0 or _ == retries-1:
                print("UI:", [(n.get('package'),n.get('text'),n.get('content-desc')) for n in nodes if n.get('text') or n.get('content-desc')][:50],flush=True)
            for n in nodes:
                name=n.get('content-desc','')+' '+n.get('text','')
                if (label.casefold() == n.get('text','').strip().casefold() or label in n.get('content-desc','')) and (n.get('package') == pkg or label in ('Allow','While using the app','OK','Got it','Skip','Not now','允许','确定','跳过')):
                    x,y,X,Y=map(int,re.findall(r'\d+',n.get('bounds')))
                    if X>x and Y>y:
                        shell('input','tap',str((x+X)//2),str((y+Y)//2))
                        print('Tapped',label,flush=True);time.sleep(1);return True
            (out/'last-ui.xml').write_bytes(ET.tostring(root, encoding='utf-8'))
        except Exception as e: print(type(e).__name__,flush=True)
        time.sleep(1)
    return False
def logs():
    return run('adb','logcat','-d','-v','epoch','AlarmScheduler:D','AlarmReceiver:D','AlarmRingingService:D','*:S')
try:
    print(run('adb','install','-g','apk/app-debug.apk'),flush=True)
    print(shell('pm','path',pkg),flush=True)
    print(run('adb','root'),flush=True);run('adb','wait-for-device')
    # Only the disposable emulator is changed. Make the stock launcher settle
    # and keep system ANR popups from stealing focus; app focus is still checked.
    assert shell('getprop','sys.boot_completed') == '1'
    shell('settings','put','global','hide_error_dialogs','1')
    shell('wm','size','720x1280')
    shell('wm','density','280')
    shell('input','keyevent','224')
    shell('wm','dismiss-keyguard')
    # Record the test prerequisite explicitly. Grant on this test emulator
    # before startup so the first-run system dialog cannot intercept Flutter.
    shell('dumpsys','deviceidle','whitelist','+'+pkg)
    print('Battery optimization exception for this test:',shell('dumpsys','deviceidle','whitelist').count(pkg),flush=True)
    time.sleep(6)
    shell('settings','put','global','auto_time','0')
    shell('settings','put','global','auto_time_zone','0')
    shell('setprop','persist.sys.timezone','UTC')
    shell('cmd','appops','set',pkg,'SCHEDULE_EXACT_ALARM','allow')
    print(shell('cmd','appops','get',pkg,'SCHEDULE_EXACT_ALARM'),flush=True)
    run('adb','logcat','-c')
    print(shell('am','start','-W','-n',pkg+'/.MainActivity'),flush=True)
    if not tap('添加闹钟', 2):
        initial=run('adb','logcat','-d','-v','threadtime','flutter:V','AndroidRuntime:E','ActivityTaskManager:I','*:S')
        (out/'first-launch.txt').write_text(initial)
        if 'DatabaseException' in initial:
            print('First launch hit a database exception. Relaunching without clearing data.',flush=True)
            shell('am','force-stop',pkg)
            time.sleep(2)
            print(shell('am','start','-W','-n',pkg+'/.MainActivity'),flush=True)
        for i in range(4):
            if tap('添加闹钟', 1): break
            for label in ['Allow','OK','允许','确定']:
                if tap(label,1): break
        else:
            raise AssertionError('Add button inaccessible after test relaunch')
    # Let first-start initialization finish before setting only the guest clock.
    shell('date','121406572026.00')
    print('Guest clock',shell('date'),flush=True)
    assert tap('一次性'), 'Repeat menu inaccessible'
    assert tap('每天'), 'Daily option inaccessible'
    assert tap('保存'), 'Save inaccessible'
    time.sleep(2)
    log=logs();print(log,flush=True)
    match=re.search(r'Scheduled alarmId=(\d+) plannedEpochMillis=(\d+) mode=(\w+)',log)
    assert match
    alarm_id,epoch,mode=match.groups()
    target=int(epoch)//1000
    assert datetime.fromtimestamp(target,timezone.utc)==datetime(2026,12,14,7,tzinfo=timezone.utc)
    # Do not change the guest clock after scheduling; wait for real delivery.
    assert mode in ('exact', 'alarmClock'), mode
    assert int(shell('date','+%s')) < target, 'Setup ran past 07:00'
    shell('input','keyevent','223')
    print(shell('dumpsys','power').split('mWakefulness=')[1].splitlines()[0],flush=True)
    (out/'before.txt').write_text(shell('dumpsys','alarm'))
    deadline = time.monotonic() + 220
    while time.monotonic() < deadline:
        if 'Player started alarmId='+alarm_id in logs(): break
        time.sleep(2)
    log=logs(); print(log,flush=True)
    fired=next(l for l in log.splitlines() if 'Alarm fired! alarmId='+alarm_id+' ' in l+' ')
    started=next(l for l in log.splitlines() if 'Player started alarmId='+alarm_id+' ' in l+' ')
    for line in (fired, started):
        stamp=float(line.strip().split()[0])
        assert 0 <= stamp-target < 15, (stamp-target,line)
    shell('input','keyevent','224');shell('wm','dismiss-keyguard')
    assert tap('关闭'), 'Dismiss inaccessible'
    expected=(target+86400)*1000
    for _ in range(20):
        if 'plannedEpochMillis='+str(expected) in logs(): break
        time.sleep(1)
    assert re.search('Scheduled alarmId='+alarm_id+' plannedEpochMillis='+str(expected),logs())
    print('Next daily alarm verified',expected,flush=True)
finally:
    (out/'screen.png').write_bytes(subprocess.check_output(['adb','exec-out','screencap','-p'],timeout=20))
    startup=run('adb','logcat','-d','-v','threadtime','flutter:V','AndroidRuntime:E','ActivityTaskManager:I','*:S')
    (out/'startup.txt').write_text(startup)
    print(startup[-18000:],flush=True)
    if (out/'last-ui.xml').exists():
        r=ET.parse(out/'last-ui.xml')
        print('Last UI',[(n.get('package'),n.get('class'),n.get('resource-id'),n.get('text'),n.get('content-desc')) for n in r.iter('node')][:40],flush=True)
    (out/'alarm-log.txt').write_text(logs())
    print(logs(),flush=True)
