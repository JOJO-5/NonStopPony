import re, subprocess, time, xml.etree.ElementTree as ET
from pathlib import Path

pkg='com.example.alarm_clock'
out=Path('evidence')
out.mkdir(exist_ok=True)
def call(*args):
    return subprocess.check_output(args,timeout=50).decode().strip()
def shell(*args):
    return call('adb','shell',*args)
def tap(label, retries=5):
    for _ in range(retries):
        shell('rm','-f','/sdcard/upgrade.xml')
        shell('uiautomator','dump','/sdcard/upgrade.xml')
        raw=call('adb','exec-out','cat','/sdcard/upgrade.xml')
        (out/'last-ui.xml').write_text(raw)
        for n in ET.fromstring(raw).iter('node'):
            if n.get('package')!=pkg:
                continue
            if all(label != value for value in (n.get('text',''), *n.get('content-desc','').splitlines())):
                continue
            x,y,X,Y=map(int,re.findall(r'\d+',n.get('bounds')))
            if X>x and Y>y:
                shell('input','tap',str((x+X)//2),str((y+Y)//2))
                print('Tapped:',label,flush=True)
                time.sleep(1)
                return True
        print('Looking for',label,[(n.get('text'),n.get('content-desc')) for n in ET.fromstring(raw).iter('node') if n.get('text') or n.get('content-desc')],flush=True)
        time.sleep(1)
    return False
def logs():
    return call('adb','logcat','-d','-v','epoch','AlarmScheduler:D','AlarmReceiver:D','AlarmRingingService:D','AlarmRescheduleWorker:D','BootReceiver:D','*:S')
try:
    assert 'Success' in call('adb','install','-g','apk/baseline.apk')
    call('adb','root')
    call('adb','wait-for-device')
    shell('wm','size','720x1280')
    shell('wm','density','280')
    shell('input','keyevent','224')
    shell('wm','dismiss-keyguard')
    shell('dumpsys','deviceidle','whitelist','+'+pkg)
    shell('cmd','appops','set',pkg,'SCHEDULE_EXACT_ALARM','allow')
    shell('settings','put','global','auto_time','0')
    shell('settings','put','global','auto_time_zone','0')
    shell('setprop','persist.sys.timezone','UTC')
    print(shell('am','start','-W','-n',pkg+'/.MainActivity'))
    shell('date','121406552026.00')
    time.sleep(2)
    assert tap('添加闹钟'), 'Could not open signed stable alarm editor'
    assert tap('一次性 · 响铃一次'), 'Could not open repeat options'
    assert tap('每天 · 周一至周日'), 'Could not choose daily repeat'
    for _ in range(6):
        if tap('保存',1):
            break
        shell('input','swipe','335','1040','330','380','630')
        time.sleep(.5)
    else:
        raise AssertionError('Could not save baseline repeating alarm after scrolling')
    target=1797231600
    assert 30 < target-int(shell('date','+%s')) < 300
    (out/'alarm-before.txt').write_text(shell('dumpsys','alarm'))
    shell('input','keyevent','3')
    shell('input','keyevent','223')
    call('adb','logcat','-c')
    assert 'Success' in call('adb','install','-r','apk/candidate.apk')
    # Do not launch the new app before due time; its package replacement path must recover.
    print('Upgrade succeeded; not launching the new app.')
    (out/'alarm-after-upgrade.txt').write_text(shell('dumpsys','alarm'))
    deadline=time.monotonic()+target-int(shell('date','+%s'))+35
    while time.monotonic()<deadline:
        log=logs()
        if 'Player started alarmId=' in log:
            time.sleep(4)
            break
        time.sleep(2)
    log=logs()
    fired=re.findall(r'(\d+\.\d+)\s+\d+\s+\d+\s+D AlarmReceiver\s*:\s*Alarm fired! alarmId=(\d+) plannedEpochMillis=(\d+)',log)
    matches=[(float(when),aid) for when,aid,plan in fired if int(plan)==target*1000]
    assert len(matches)==1, ('Expected exactly one matching reach',matches)
    when,aid=matches[0]
    assert 0<=when-target<15,when-target
    assert f'Player started alarmId={aid}' in log
    expected=(target+86400)*1000
    assert f'Scheduled alarmId={aid} plannedEpochMillis={expected}' in log
    print('SIGNED UPGRADE PASS: existing alarm rang once, player started, and next day remained 07:00.')
finally:
    (out/'alarm-upgrade-log.txt').write_text(logs())
    print(logs())
