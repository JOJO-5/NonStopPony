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
    shell('uiautomator','dump','/sdcard/window.xml')
    return ET.fromstring(run('adb','exec-out','cat','/sdcard/window.xml'))
def tap(label, retries=6):
    for _ in range(retries):
        try:
            root = tree()
            nodes=list(root.iter('node'))
            if _ == 0 or _ == retries-1:
                print("UI:", [(n.get('package'),n.get('text'),n.get('content-desc')) for n in nodes if n.get('text') or n.get('content-desc')][:50],flush=True)
            for n in nodes:
                name=n.get('content-desc','')+' '+n.get('text','')
                if label in name:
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
    shell('settings','put','global','auto_time','0')
    shell('settings','put','global','auto_time_zone','0')
    shell('setprop','persist.sys.timezone','UTC')
    shell('date','121406552026.00')
    print('Guest clock',shell('date'),flush=True)
    shell('dumpsys','deviceidle','whitelist','+'+pkg)
    run('adb','logcat','-c')
    print(shell('am','start','-W','-n',pkg+'/.MainActivity'),flush=True)
    for i in range(4):
        if tap('添加闹钟',1): break
        print("Foreground:",[l for l in shell('dumpsys','window').splitlines() if 'mCurrentFocus' in l][:1],flush=True)
        for system_label in ['Allow','While using the app','OK','Got it','Skip','Not now','允许','确定','跳过']:
            if tap(system_label,1): break
    else:
        raise AssertionError('Add button inaccessible')
    assert True, 'Add button inaccessible'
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
    # Move only the guest clock, while still before the scheduled time.
    shell('date','121406592026.05')
    shell('input','keyevent','223')
    print(shell('dumpsys','power').split('mWakefulness=')[1].splitlines()[0],flush=True)
    (out/'before.txt').write_text(shell('dumpsys','alarm'))
    for _ in range(50):
        if 'Player started alarmId='+alarm_id in logs(): break
        time.sleep(2)
    log=logs(); print(log,flush=True)
    assert 'Alarm fired! alarmId='+alarm_id in log and 'Player started alarmId='+alarm_id in log
    shell('input','keyevent','224');shell('wm','dismiss-keyguard')
    assert tap('关闭'), 'Dismiss inaccessible'
    expected=(target+86400)*1000
    for _ in range(20):
        if 'plannedEpochMillis='+str(expected) in logs(): break
        time.sleep(1)
    assert re.search('Scheduled alarmId='+alarm_id+' plannedEpochMillis='+str(expected),logs())
    print('Next daily alarm verified',expected,flush=True)
finally:
    print(run('adb','logcat','-d','-t','450','flutter:V','AndroidRuntime:E','ActivityTaskManager:I','*:S')[-14000:],flush=True)
    if (out/'last-ui.xml').exists():
        r=ET.parse(out/'last-ui.xml')
        print('Last UI',[(n.get('package'),n.get('class'),n.get('resource-id'),n.get('text'),n.get('content-desc')) for n in r.iter('node')][:40],flush=True)
    (out/'alarm-log.txt').write_text(logs())
    print(logs(),flush=True)
