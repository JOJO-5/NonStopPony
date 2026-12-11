import re, subprocess, time, xml.etree.ElementTree as ET
from pathlib import Path

pkg='com.example.alarm_clock'
out=Path('evidence')
out.mkdir(exist_ok=True)
def run(*args):
    return subprocess.check_output(args,timeout=40).decode().strip()
def adb(*args):
    return run('adb','shell',*args)
def capture(name):
    xml=ET.tostring(tree(),encoding='utf-8')
    (out/(name+'.xml')).write_bytes(xml)
    (out/(name+'.png')).write_bytes(subprocess.check_output(['adb','exec-out','screencap','-p'],timeout=20))
def tree():
    adb('rm','-f','/sdcard/current.xml')
    adb('uiautomator','dump','/sdcard/current.xml')
    return ET.fromstring(run('adb','exec-out','cat','/sdcard/current.xml'))
def matches(label,node):
    return label==node.get('text','') or label==node.get('content-desc','') or label in node.get('content-desc','').splitlines()
def find(label,retries=4):
    for _ in range(retries):
        nodes=list(tree().iter('node'))
        for node in reversed(nodes):
            if node.get('package')==pkg and matches(label,node):
                return node
        print('Not found:',label,'UI:',[(node.get('text'),node.get('content-desc')) for node in nodes if node.get('text') or node.get('content-desc')][:40])
        time.sleep(1)
    return None
def tap(label):
    node=find(label)
    assert node is not None,label
    x,y,x1,y1=map(int,re.findall(r'\d+',node.get('bounds')))
    assert x1>x and y1>y
    adb('input','tap',str((x+x1)//2),str((y+y1)//2))
    time.sleep(.8)
try:
    assert adb('getprop','sys.boot_completed')=='1'
    assert 'Success' in run('adb','install','-g','apk/app-debug.apk')
    adb('settings','put','global','hide_error_dialogs','1')
    adb('wm','size','720x1280')
    adb('wm','density','320')
    adb('input','keyevent','224')
    adb('wm','dismiss-keyguard')
    adb('dumpsys','deviceidle','whitelist','+'+pkg)
    adb('cmd','appops','set',pkg,'SCHEDULE_EXACT_ALARM','allow')
    failures=0
    for n in range(1,6):
        # This throwaway emulator contains no user data.
        assert adb('pm','clear',pkg)=='Success'
        adb('dumpsys','deviceidle','whitelist','+'+pkg)
        adb('cmd','appops','set',pkg,'SCHEDULE_EXACT_ALARM','allow')
        adb('pm','grant',pkg,'android.permission.POST_NOTIFICATIONS')
        run('adb','logcat','-c')
        print('Clean launch',n,adb('am','start','-W','-n',pkg+'/.MainActivity'))
        opened=find('添加闹钟',6) is not None
        log=run('adb','logcat','-d','-v','threadtime','flutter:V','AndroidRuntime:E','ActivityTaskManager:I','*:S')
        db_error='Unhandled Exception: DatabaseException' in log
        print('BASELINE TRIAL',n,'opened=',opened,'database_error=',db_error)
        (out/f'baseline-{n}.txt').write_text(log)
        capture(f'baseline-{n}')
        if db_error or not opened: failures+=1
    assert failures==0, f'{failures} / 5 signed baseline launches blocked'
finally:
    (out/'final.png').write_bytes(subprocess.check_output(['adb','exec-out','screencap','-p'],timeout=20))
    (out/'app-log.txt').write_text(run('adb','logcat','-d','-v','threadtime','flutter:V','AndroidRuntime:E','ActivityTaskManager:I','*:S'))
    print((out/'app-log.txt').read_text()[-23000:])
