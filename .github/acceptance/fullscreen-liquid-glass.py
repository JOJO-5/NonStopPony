"""Drive the real Android UI and keep both settled screens and tap evidence."""

import re
import subprocess
import time
import xml.etree.ElementTree as ET
from pathlib import Path

from PIL import Image

OUTPUT = Path('preview')
PACKAGE = 'com.example.alarm_clock'


def adb(*args):
    return subprocess.check_output(['adb', *args], timeout=35)


def shell(*args):
    return adb('shell', *args)


def nodes():
    for _ in range(4):
        try:
            shell('rm', '-f', '/sdcard/fullscreen-glass.xml')
            shell('uiautomator', 'dump', '/sdcard/fullscreen-glass.xml')
            xml = adb('exec-out', 'cat', '/sdcard/fullscreen-glass.xml')
            (OUTPUT / 'last-ui.xml').write_bytes(xml)
            return list(ET.fromstring(xml).iter('node'))
        except (subprocess.SubprocessError, ET.ParseError):
            time.sleep(0.5)
    raise RuntimeError('Could not read the accessible Android UI')


def position(label, exact=True):
    for node in nodes():
        labels = [node.get('text', ''), *node.get('content-desc', '').splitlines()]
        if any(text.strip() == label if exact else label in text for text in labels):
            left, top, right, bottom = map(int, re.findall(r'\d+', node.get('bounds', '')))
            if right > left and bottom > top:
                return str((left + right) // 2), str((top + bottom) // 2)
    return None


def tap(label, exact=True):
    point = position(label, exact)
    if not point:
        return False
    shell('input', 'tap', *point)
    time.sleep(0.7)
    print('Tapped', label)
    return True


def capture(name):
    file = OUTPUT / f'{name}.png'
    file.write_bytes(adb('exec-out', 'screencap', '-p'))
    with Image.open(file) as image:
        assert image.size == (780, 1688), (name, image.size)


def open_app():
    shell('am', 'start', '-W', '-n', f'{PACKAGE}/.MainActivity')
    for _ in range(3):
        time.sleep(4)
        capture('00-launch')
        if position('添加闹钟', False):
            return
        if tap('Allow') or tap('ALLOW') or tap('允许'):
            continue
        shell('input', 'keyevent', '224')
        shell('wm', 'dismiss-keyguard')
    raise RuntimeError('Alarm home did not open')


def record_navigation(point):
    media = '/sdcard/fullscreen-dock.mp4'
    recorder = subprocess.Popen([
        'adb', 'shell', 'screenrecord', '--time-limit', '6',
        '--size', '390x844', '--bit-rate', '5200000', media,
    ])
    try:
        time.sleep(0.8)
        click = subprocess.Popen(['adb', 'shell', 'input', 'tap', *point])
        time.sleep(0.09)
        capture('02-tap-first-probe')
        capture('03-tap-next-probe')
        assert click.wait(timeout=8) == 0
        assert position('精确闹钟权限', False), 'Settings did not render after the tap'
        assert position('默认铃声', False), 'Could not find the common preferences'
        capture('04-settings-settled')
    finally:
        if recorder.wait(timeout=15) == 0:
            adb('pull', media, str(OUTPUT / 'dock-navigation.mp4'))


def main():
    OUTPUT.mkdir(exist_ok=True)
    shell('wm', 'size', '780x1688')
    shell('wm', 'density', '320')
    shell('settings', 'put', 'system', 'font_scale', '1.0')
    shell('input', 'keyevent', '224')
    shell('wm', 'dismiss-keyguard')
    assert b'Success' in adb('install', '-g', 'preview-apk/app-debug.apk')
    shell('cmd', 'appops', 'set', PACKAGE, 'SCHEDULE_EXACT_ALARM', 'allow')
    adb('logcat', '-c')
    open_app()

    for repeat in ('每天 · 周一至周日', '工作日'):
        assert tap('添加闹钟', False), 'Add alarm'
        if tap('一次性 · 响铃一次', False) and not tap(repeat, False):
            shell('input', 'keyevent', '4')
        assert tap('保存'), 'Save alarm'
    time.sleep(5)
    assert sum(
        '闹钟启用状态' in node.get('content-desc', '') for node in nodes()
    ) == 2, 'Expected two alarms created through the editor'
    settings = position('设置')
    assert settings, 'Could not locate the existing Settings tab'
    capture('01-home-settled')
    record_navigation(settings)
    assert tap('闹钟'), 'Could not return to the alarm tab'
    assert position('添加闹钟', False), 'Alarm tab did not render'
    capture('05-home-returned')

    logs = adb('logcat', '-d', '-v', 'brief', 'flutter:V', 'AndroidRuntime:E', '*:S').decode()
    assert 'Impeller rendering backend (OpenGLES)' in logs
    assert not any(word in logs for word in (
        'A RenderFlex overflowed', 'EXCEPTION CAUGHT BY', 'FATAL EXCEPTION',
    )), logs[-6000:]


if __name__ == '__main__':
    try:
        main()
    finally:
        try:
            (OUTPUT / 'renderer.log').write_bytes(
                adb('logcat', '-d', '-v', 'brief', 'flutter:V', 'AndroidRuntime:E', '*:S')
            )
        except subprocess.SubprocessError:
            pass
