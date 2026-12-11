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
    snap('03-home-with-save-feedback')

    # Start the recording at the first timer transition rather than while editing.
    record = sp.Popen([
        'adb', 'shell', 'screenrecord', '--time-limit', '9',
        '--bit-rate', '6500000', '--size', '780x1688', '/sdcard/dock-motion.mp4',
    ])
    time.sleep(.45)
    shell('input','tap',*tabs['计时'])
    time.sleep(.5)
    snap('04-timer-with-save-feedback')
    assert position('倒计时', exact=False), 'Timer did not open'
    snap('05-timer-settled')
    for name, delay in (('秒表', .18), ('设置', .18), ('计时', .65), ('闹钟', .7)):
        shell('input','tap',*tabs[name])
        time.sleep(delay)
    assert position('添加闹钟', exact=False), 'Alarm tab did not reopen'
    snap('06-home-two-alarms-settled')
    assert record.wait(timeout=15) == 0, 'Screen recording failed'
    adb('pull','/sdcard/dock-motion.mp4',str(out/'dock-motion.mp4'))
    for name, target in [('日程','工作与休息'),('秒表','秒表计次'),('计时','倒计时')]:
        assert tap(name), name
        assert position(target, False), target
        snap({'日程':'07-schedule','秒表':'08-stopwatch','计时':'09-timer'}[name])
    assert tap('设置')
    assert position('精确闹钟权限', False)
    assert position('已可用', False)
    assert position('默认铃声', False)
    assert not position('打开系统应用设置'), 'Troubleshooting must start collapsed'
    snap('10-settings-top')

    def seek(label, width, height, tries=8):
        for _ in range(tries):
            if position(label, False):
                return True
            shell('input','swipe',str(width//2),str(int(height*.76)),
                  str(width//2),str(int(height*.45)),'370')
            time.sleep(.3)
        return False

    assert seek('响铃排障', 780, 1688)
    snap('11-settings-collapsed')
    assert tap('响铃排障',False)
    assert seek('打开系统应用设置', 780, 1688)
    snap('12-settings-troubleshooting')
    assert seek('关于战马闹钟', 780, 1688)
    assert tap('关于战马闹钟',False)
    assert position('关于'), 'About did not open'
    snap('13-about')
    shell('input','keyevent','4')
    time.sleep(.7)
    assert position('设置'), 'Did not return to settings'

    shell('settings','put','system','font_scale','1.35')
    shell('wm','size','720x1520')
    shell('am','force-stop',pkg)
    shell('am','start','-n',pkg+'/.MainActivity')
    time.sleep(5)
    assert tap('设置')
    assert position('精确闹钟权限', False)
    snap('14-settings-360dp-large-top')
    assert seek('关于战马闹钟', 720, 1520)
    snap('15-settings-360dp-large-end')
    assert tap('关于战马闹钟',False)
    assert position('关于')
    shell('input','keyevent','4')
    time.sleep(.6)
    assert tap('闹钟')
    assert position('已启用',False)
    logs = adb('logcat','-d','-v','brief','flutter:V','AndroidRuntime:E','*:S').decode()
    assert not any(word in logs for word in ('A RenderFlex overflowed','EXCEPTION CAUGHT BY','FATAL EXCEPTION')), logs[-6000:]
    assert 'Impeller rendering backend (OpenGLES)' in adb(
        'logcat','-d','-v','brief','flutter:V','AndroidRuntime:E','*:S'
    ).decode(), 'Expected Impeller GLES'
    print('Saved two alarms, switched to timer with feedback, and recorded rapid tab changes.', flush=True)
finally:
    try:
        (out/'renderer.log').write_bytes(adb('logcat','-d','-v','brief','flutter:V','AndroidRuntime:E','*:S'))
    except (sp.CalledProcessError,sp.TimeoutExpired):
        pass
