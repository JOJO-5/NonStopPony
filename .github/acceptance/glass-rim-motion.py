import re
import subprocess as sp
import time
import xml.etree.ElementTree as ET
from pathlib import Path

out=Path('preview')
out.mkdir(exist_ok=True)
pkg='com.example.alarm_clock'
def adb(*args):
    return sp.check_output(['adb',*args],timeout=35)
def shell(*args):
    return adb('shell',*args)
def snap(name):
    data=adb('exec-out','screencap','-p')
    assert data.startswith(b'\x89PNG'),name
    (out/(name+'.png')).write_bytes(data)
def nodes():
    for _ in range(4):
        try:
            shell('rm','-f','/sdcard/long-ui.xml')
            shell('uiautomator','dump','/sdcard/long-ui.xml')
            xml=adb('exec-out','cat','/sdcard/long-ui.xml')
            (out/'last-ui.xml').write_bytes(xml)
            return list(ET.fromstring(xml).iter('node'))
        except (sp.CalledProcessError,sp.TimeoutExpired,ET.ParseError):
            time.sleep(.5)
    return []
def tap(label,exact=True):
    for n in nodes():
        labels=[n.get('text',''),*n.get('content-desc','').splitlines()]
        if any(x.strip()==label if exact else label in x for x in labels):
            rect=re.findall(r'\d+',n.get('bounds',''))
            if len(rect)!=4: continue
            x,y,X,Y=map(int,rect)
            if X<=x or Y<=y: continue
            shell('input','tap',str((x+X)//2),str((y+Y)//2))
            time.sleep(.8)
            print('Tapped',label,flush=True)
            return True
    return False
try:
    assert b'Success' in adb('install','-g','build/app/outputs/flutter-apk/app-debug.apk')
    shell('wm','size','780x1688')
    shell('wm','density','320')
    shell('input','keyevent','224')
    shell('wm','dismiss-keyguard')
    shell('dumpsys','deviceidle','whitelist','+'+pkg)
    shell('cmd','appops','set',pkg,'SCHEDULE_EXACT_ALARM','allow')
    adb('logcat','-c')
    shell('am','start','-n',pkg+'/.MainActivity')
    time.sleep(7)
    tap('ALLOW')
    snap('01-home-empty')
    record=sp.Popen(['adb','shell','screenrecord','--time-limit','49','--size','780x1688','/sdcard/dock-motion.mp4'])
    for i in range(2):
        assert tap('添加闹钟',False),'Add action not accessible'
        if i==0:
            snap('02-editor')
        if tap('一次性 · 响铃一次',False):
            if i==0:
                tap('每天 · 周一至周日',False)
            else:
                if not tap('工作日',False):
                    shell('input','keyevent','4')
        assert tap('保存'),'Save not accessible'
    snap('03-home-two-alarms')
    assert tap('计时'),'Timer tab not accessible'
    snap('04-timer-selected')
    time.sleep(5)
    snap('05-timer-after-toast')
    for label in ('秒表','设置','闹钟','计时'):
        assert tap(label), label
    record.wait(timeout=55)
    adb('pull','/sdcard/dock-motion.mp4',str(out/'dock-motion.mp4'))
    print('Capture complete: save and timer tab both exercised.',flush=True)
finally:
    try:
        (out/'renderer.log').write_bytes(adb('logcat','-d','-v','brief','flutter:V','AndroidRuntime:E','*:S'))
    except (sp.CalledProcessError,sp.TimeoutExpired):
        pass
