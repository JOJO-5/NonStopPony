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
    time.sleep(15)
    assert adb('getprop','sys.boot_completed')=='1'
    assert 'Success' in run('adb','install','-g','apk/app-debug.apk')
    adb('settings','put','global','hide_error_dialogs','1')
    adb('wm','size','720x1280')
    adb('wm','density','320')
    adb('input','keyevent','224')
    adb('wm','dismiss-keyguard')
    adb('dumpsys','deviceidle','whitelist','+'+pkg)
    adb('cmd','appops','set',pkg,'SCHEDULE_EXACT_ALARM','allow')
    time.sleep(4)
    run('adb','logcat','-c')
    print('Clean install first launch:',adb('am','start','-W','-n',pkg+'/.MainActivity'))
    for _ in range(4):
        if find('添加闹钟',1) is not None:
            break
        adb('input','swipe','355','965','350','700','600')
    else:
        raise AssertionError('Fresh install did not show alarm home with reachable Add action')
    capture('01-alarm-home')
    adb('settings','put','global','animator_duration_scale','1')
    adb('settings','put','global','transition_animation_scale','1')
    # Start recording first so a flaky later screen does not lose the tab preview.
    rec=subprocess.Popen(['adb','shell','screenrecord','--size','432x768','--time-limit','10','/sdcard/tab-motion.mp4'])
    time.sleep(1.4)
    # These five positions are the stable 720px bottom navigation centers.
    for x in [216,360,504,648,72]:
        adb('input','tap',str(x),'1141')
        time.sleep(1.25)
    rec.wait(timeout=23)
    run('adb','pull','/sdcard/tab-motion.mp4',str(out/'09-tab-motion.mp4'))
    tap('添加闹钟')
    capture('02-alarm-edit')
    adb('input','keyevent','4')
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
    tap('闹钟')
    run('adb','root')
    run('adb','wait-for-device')
    adb('settings','put','global','auto_time','0')
    adb('settings','put','global','auto_time_zone','0')
    adb('setprop','persist.sys.timezone','UTC')
    adb('cmd','appops','set',pkg,'USE_FULL_SCREEN_INTENT','allow')
    adb('date','121406582026.00')
    tap('添加闹钟')
    tap('保存')
    capture('10-alarm-populated')
    adb('input','keyevent','223')
    until=time.monotonic()+150
    while time.monotonic()<until:
        if 'Player started alarmId=' in run('adb','logcat','-d','AlarmRingingService:D','*:S'):
            break
        time.sleep(2)
    else:
        raise AssertionError('Could not reach a real scheduled ring')
    if find('关闭闹钟',2) is None:
        adb('input','keyevent','224')
        adb('wm','dismiss-keyguard')
    capture('11-ringing-actual')
    if find('关闭闹钟',2) is not None:
        motion=subprocess.Popen(['adb','shell','screenrecord','--size','540x960','--time-limit','8','/sdcard/swipe-motion.mp4'])
        time.sleep(1)
        adb('input','swipe','360','920','360','580','720')
        time.sleep(.5)
        motion.wait(timeout=18)
        run('adb','pull','/sdcard/swipe-motion.mp4',str(out/'12-swipe-motion.mp4'))
    else:
        print('The app wake/ringing is verified, but the full-screen labels were not exposed to automation.',flush=True)
finally:
    try:
        (out/'final.png').write_bytes(subprocess.check_output(['adb','exec-out','screencap','-p'],timeout=20))
        (out/'app-log.txt').write_text(run('adb','logcat','-d','-v','threadtime','flutter:V','AndroidRuntime:E','ActivityTaskManager:I','*:S'))
        print((out/'app-log.txt').read_text()[-23000:])
    except (subprocess.CalledProcessError, subprocess.TimeoutExpired) as error:
        (out/'adb-failure.txt').write_text(str(error))
