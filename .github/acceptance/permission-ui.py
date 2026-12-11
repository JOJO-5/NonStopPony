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
    run('adb','logcat','-c')
    print('Clean install first launch:',adb('am','start','-W','-n',pkg+'/.MainActivity'))
    for _ in range(4):
        if find('添加闹钟',1) is not None:
            break
        adb('input','swipe','355','965','350','700','600')
    else:
        raise AssertionError('Fresh install did not show alarm home with reachable Add action')
    capture('01-alarm-home')
    tap('添加闹钟')
    capture('02-alarm-edit')
    tap('返回')
    for label,name in [('日程','03-schedule'),('计时','04-timer'),('秒表','05-stopwatch'),('设置','06-settings')]:
        tap(label)
        capture(name)
    for _ in range(14):
        if find('已可用 · 系统允许精确排程',1) is not None:
            break
        adb('input','swipe','355','875','350','660','620')
    else:
        raise AssertionError('Exact alarm label never showed the actual allowed state')
    capture('07-permission-allowed')
    adb('input','keyevent','3')
    adb('am','start','-W','-n',pkg+'/.MainActivity')
    assert find('已可用 · 系统允许精确排程',3) is not None, 'Permission absent after resume'
    capture('08-permission-after-resume')
    log=run('adb','logcat','-d','-v','threadtime','flutter:V','AndroidRuntime:E','*:S')
    assert 'Unhandled Exception: DatabaseException' not in log, 'First-start database error'
    assert 'A RenderFlex overflowed' not in log, 'Visible layout overflow in Flutter'
    print('UI checks passed')
finally:
    (out/'final.png').write_bytes(subprocess.check_output(['adb','exec-out','screencap','-p'],timeout=20))
    (out/'app-log.txt').write_text(run('adb','logcat','-d','-v','threadtime','flutter:V','AndroidRuntime:E','ActivityTaskManager:I','*:S'))
    print((out/'app-log.txt').read_text()[-23000:])
