import json, re, subprocess, time, xml.etree.ElementTree as ET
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
                if (label.casefold() == n.get('text','').strip().casefold() or label in n.get('content-desc','')) and (n.get('package') == pkg or (n.get('package') == 'com.android.systemui' and label == '关闭闹钟') or (n.get('package') in ('android','com.android.settings','com.android.permissioncontroller') and label in ('Allow','While using the app','OK','Got it','Skip','Not now','允许','确定','跳过'))):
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
    shell('settings','put','secure','immersive_mode_confirmations','confirmed')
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
    assert mode == 'exact', mode
    results=[]
    for round_no in range(1, 6):
        # Advance only between finished rounds. Never jump across an alarm.
        if round_no > 1:
            next_preflight=datetime.fromtimestamp(target-70,timezone.utc)
            shell('date',next_preflight.strftime('%m%d%H%M%Y.%S'))
        guest_now=int(shell('date','+%s'))
        assert 20 <= target-guest_now <= 180, (round_no,guest_now,target)
        shell('input','keyevent','223')
        state=shell('dumpsys','power').split('mWakefulness=')[1].splitlines()[0].strip()
        if state == 'Awake':
            time.sleep(2)
            state=shell('dumpsys','power').split('mWakefulness=')[1].splitlines()[0].strip()
        assert state in ('Asleep','Dozing'), state
        snapshot=shell('dumpsys','alarm')
        (out/f'before-{round_no}.txt').write_text(snapshot)
        deadline=time.monotonic()+(target-guest_now)+65
        fired=started=None
        while time.monotonic() < deadline:
            for line in logs().splitlines():
                parts=line.strip().split()
                if not parts or not re.fullmatch(r'\d+\.\d+',parts[0]):
                    continue
                stamp=float(parts[0])
                if stamp < target:
                    continue
                if f'Alarm fired! alarmId={alarm_id} plannedEpochMillis={target*1000}' in line:
                    fired=fired or stamp
                if fired and stamp >= fired and f'Player started alarmId={alarm_id} ' in line+' ':
                    started=started or stamp
            if started is not None: break
            time.sleep(2)
        result={'round':round_no,'alarmId':alarm_id,'planned':target,'pre_alarm_power':state,
                'receive_delay_ms':None if fired is None else round((fired-target)*1000),
                'player_delay_ms':None if started is None else round((started-target)*1000)}
        results.append(result)
        (out/'rounds.json').write_text(json.dumps(results,ensure_ascii=False,indent=2))
        print('ROUND DELIVERY',json.dumps(result),flush=True)
        assert started is not None, ('No player start within 65s of scheduled time',round_no)
        shell('input','keyevent','224');shell('wm','dismiss-keyguard')
        # Use the notification's own Close action, not the unreliable full-screen
        # overlay or a direct service call. This is a normal user entry point.
        shell('cmd','statusbar','expand-notifications')
        if not tap('关闭闹钟',2):
            root=tree()
            for n in root.iter('node'):
                if n.get('package') == 'com.android.systemui' and n.get('resource-id','').endswith(':id/expand_button'):
                    x,y,X,Y=map(int,re.findall(r'\d+',n.get('bounds')))
                    shell('input','tap',str((x+X)//2),str((y+Y)//2))
                    break
            assert tap('关闭闹钟',3), 'Alarm notification did not expose its Close action'
        shell('cmd','statusbar','collapse')
        for _ in range(10):
            stop=next((line for line in logs().splitlines()
                       if 'ACTION_STOP_ALARM' in line and f'alarmId={alarm_id}' in line
                       and float(line.strip().split()[0]) >= target),None)
            if stop: break
            time.sleep(1)
        assert stop, 'User notification dismissal never reached ringing service'
        result['dismissed_via']='notification'
        expected=(target+86400)*1000
        assert f'Scheduled alarmId={alarm_id} plannedEpochMillis={expected} mode=exact' in logs(), 'Next fixed 07:00 was not scheduled'
        result['next_planned']=expected//1000
        (out/'rounds.json').write_text(json.dumps(results,ensure_ascii=False,indent=2))
        print('ROUND COMPLETE',json.dumps(result),flush=True)
        target+=86400
    assert all(0 <= result['player_delay_ms'] < 15000 for result in results), results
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
