"""Capture the unmodified upstream Flutter catalog with its Android renderer."""
import re
import subprocess
import time
import xml.etree.ElementTree as ET
from pathlib import Path

PACKAGE = 'dev.nonstoppony.validation.liquid_glass_widgets_example'
OUT = Path('official-preview')
OUT.mkdir(exist_ok=True)


def command(*args):
    return subprocess.check_output(['adb', *args], timeout=40)


def shell(*args):
    return command('shell', *args)


def capture(name):
    data = command('exec-out', 'screencap', '-p')
    assert data.startswith(b'\x89PNG')
    (OUT / f'{name}.png').write_bytes(data)


def tap_label(label):
    shell('uiautomator', 'dump', '/sdcard/catalog.xml')
    xml = command('exec-out', 'cat', '/sdcard/catalog.xml')
    (OUT / 'catalog-ui.xml').write_bytes(xml)
    for node in ET.fromstring(xml).iter('node'):
        labels = (node.get('text', ''), node.get('content-desc', ''))
        if any(re.search(rf'\b{re.escape(label)}\b', text) for text in labels):
            left, top, right, bottom = map(int, re.findall(r'\d+', node.get('bounds', '')))
            if right > left and bottom > top:
                shell('input', 'tap', str((left + right) // 2), str((top + bottom) // 2))
                time.sleep(3)
                print('Opened', label)
                return True
    return False


try:
    assert b'Success' in command('install', 'official-apk/app-debug.apk')
    shell('wm', 'size', '780x1688')
    shell('wm', 'density', '320')
    shell('input', 'keyevent', '224')
    shell('wm', 'dismiss-keyguard')
    command('logcat', '-c')
    activity = shell('cmd', 'package', 'resolve-activity', '--brief', PACKAGE).decode().splitlines()[-1]
    assert activity.startswith(PACKAGE + '/'), activity
    shell('am', 'start', '-W', '-n', activity)
    time.sleep(8)
    capture('01-official-catalog')
    # The first run showed Widgets at this pixel coordinate in the pinned
    # catalog. Use its actual tap target if Android returns an empty AX tree.
    if not tap_label('Widgets'):
        shell('input', 'tap', '252', '1492')
        time.sleep(5)
    capture('02-after-widgets-tap')
    for _ in range(3):
        if tap_label('Containers'):
            capture('04-official-containers')
            break
        shell('input', 'swipe', '390', '1300', '390', '510', '370')
        time.sleep(1)
    # Read and compare the full frame separately from status/nav bars.
    from PIL import Image, ImageChops
    with Image.open(OUT / '01-official-catalog.png') as before:
        with Image.open(OUT / '02-after-widgets-tap.png') as after:
            viewport = (0, 130, 780, 1410)
            changed = ImageChops.difference(
                before.convert('RGB').crop(viewport), after.convert('RGB').crop(viewport)
            )
            assert changed.getbbox(), 'Official catalog froze after navigating to Widgets'
    logs = command('logcat', '-d', '-v', 'brief', 'flutter:V', 'AndroidRuntime:E', '*:S').decode()
    assert 'Using the Impeller rendering backend' in logs, logs[-4500:]
    assert 'FATAL EXCEPTION' not in logs, logs[-4500:]
finally:
    (OUT / 'renderer.log').write_bytes(
        command('logcat', '-d', '-v', 'brief', 'flutter:V', 'AndroidRuntime:E', '*:S')
    )
