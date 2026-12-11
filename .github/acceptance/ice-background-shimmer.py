import re
import shlex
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
def tap_frame(point, name):
    x, y = point
    command = f'input tap {int(x)} {int(y)}; sleep 0.11; screencap -p'
    data = adb('exec-out', 'sh', '-c', shlex.quote(command))
    assert data.startswith(b'\x89PNG'), name
    (out / (name + '.png')).write_bytes(data)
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
def position(label, exact=True):
    for n in nodes():
        labels = [n.get('text',''), *n.get('content-desc','').splitlines()]
        if any(x.strip() == label if exact else label in x for x in labels):
            rect = re.findall(r'\d+', n.get('bounds',''))
            if len(rect) != 4:
                continue
            left, top, right, bottom = map(int, rect)
            if right > left and bottom > top:
                return str((left + right)//2), str((top + bottom)//2)
    return None


def tap(label, exact=True, pause=.8):
    point = position(label, exact)
    if point is None:
        return False
    shell('input','tap',*point)
    time.sleep(pause)
    print('Tapped', label, flush=True)
    return True
try:
    assert b'Success' in adb('install','-g','glass-apk/app-debug.apk')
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
    tabs = {name: position(name) for name in ('计时', '秒表', '设置', '闹钟')}
    assert all(tabs.values()), tabs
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
        assert tap('保存', pause=.5), 'Save not accessible'
    time.sleep(7)
    snap('03-home-static')
    record = sp.Popen([
        'adb','shell','screenrecord','--time-limit','8','--bit-rate','7200000',
        '--size','780x1688','/sdcard/ice-background-shimmer.mp4',
    ])
    time.sleep(.55)
    # Below the two alarms and above the dock, on the uncovered background.
    tap_frame((630, 1370), '04-home-after-tap')
    time.sleep(.70)
    tap_frame(tabs['设置'], '05-settings-after-tab')
    time.sleep(.82)
    snap('06-settings-static')
    assert position('精确闹钟权限', False), 'Settings did not open'
    assert position('默认铃声', False), 'Common preferences are missing'
    shell('input','tap',*tabs['闹钟'])
    time.sleep(.65)
    assert position('添加闹钟', False), 'Alarm tab did not reopen'
    assert record.wait(timeout=15) == 0, 'Screen recording failed'
    adb('pull','/sdcard/ice-background-shimmer.mp4',str(out/'ice-background-shimmer.mp4'))
    logs = adb('logcat','-d','-v','brief','flutter:V','AndroidRuntime:E','*:S').decode()
    assert not any(word in logs for word in ('A RenderFlex overflowed','EXCEPTION CAUGHT BY','FATAL EXCEPTION')), logs[-6000:]
    assert 'Impeller rendering backend (OpenGLES)' in logs
    print('Captured background tap, settings navigation, and settled screens.', flush=True)
finally:
    try:
        (out/'renderer.log').write_bytes(adb('logcat','-d','-v','brief','flutter:V','AndroidRuntime:E','*:S'))
    except (sp.CalledProcessError,sp.TimeoutExpired):
        pass
