import re, subprocess as sp, time, xml.etree.ElementTree as ET
from pathlib import Path

def call(*args):
    return sp.check_output(['adb',*args],timeout=35)
def sh(*args):
    return call('shell',*args)
def snap(name):
    pic=call('exec-out','screencap','-p')
    assert pic.startswith(b'\x89PNG')
    (out/(name+'.png')).write_bytes(pic)
def node_info():
    for _ in range(4):
        try:
            sh('rm','-f','/sdcard/glass.xml')
            sh('uiautomator','dump','/sdcard/glass.xml')
            payload=call('exec-out','cat','/sdcard/glass.xml')
            return list(ET.fromstring(payload).iter('node'))
        except (ET.ParseError, sp.CalledProcessError, sp.TimeoutExpired):
            time.sleep(.6)
    return []
def tap_label(label):
    for n in node_info():
        vals=[n.get('text',''),*n.get('content-desc','').splitlines()]
        if label in vals:
            x,y,X,Y=map(int,re.findall(r'\d+',n.get('bounds','')))
            sh('input','tap',str((x+X)//2),str((y+Y)//2))
            return True
    return False

out=Path('evidence')
out.mkdir(exist_ok=True)
package='com.example.alarm_clock'
assert b'Success' in call('install','-g','apk/app-debug.apk')
sh('wm','size','720x1280')
sh('wm','density','320')
sh('input','keyevent','224')
sh('wm','dismiss-keyguard')
sh('dumpsys','deviceidle','whitelist','+'+package)
sh('cmd','appops','set',package,'SCHEDULE_EXACT_ALARM','allow')
call('logcat','-c')
try:
    sh('am','start','-n',package+'/.MainActivity')
    time.sleep(7)
    # First screenshot comes before any extra navigation or recording.
    if tap_label('ALLOW'):
        time.sleep(2)
    snap('01-liquid-glass-home')
    if tap_label('添加闹钟'):
        time.sleep(1)
        snap('02-alarm-editor')
        sh('input','keyevent','4')
        time.sleep(1)
    if tap_label('计时'):
        time.sleep(1)
        snap('03-timer-tab')
    sh('settings','put','global','animator_duration_scale','1')
    sh('settings','put','global','transition_animation_scale','1')
    rec=sp.Popen(['adb','shell','screenrecord','--size','432x768','--time-limit','6','/sdcard/glass-motion.mp4'])
    try:
        time.sleep(1.2)
        for x in (80,220,360,500):
            sh('input','tap',str(x),'1100')
            time.sleep(.65)
        rec.wait(timeout=12)
        call('pull','/sdcard/glass-motion.mp4',str(out/'04-tab-motion.mp4'))
    finally:
        if rec.poll() is None: rec.terminate()
finally:
    try:
        (out/'renderer.log').write_bytes(call('logcat','-d','-v','brief','flutter:V','AndroidRuntime:E','*:S'))
    except (sp.CalledProcessError,sp.TimeoutExpired):
        pass
