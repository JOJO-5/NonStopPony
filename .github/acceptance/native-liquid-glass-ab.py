"""Take paired Android screenshots while preserving the same app data."""

import re
import subprocess
import time
import xml.etree.ElementTree as ET
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

OUTPUT = Path('preview')
PACKAGE = 'com.example.alarm_clock'
SIZE = (780, 1688)
CROP = (0, 930, 780, 1540)
VARIANTS = (
    ('off', '01-native-glass-off'),
    ('on', '02-native-glass-on'),
)


def adb(*args):
    return subprocess.check_output(['adb', *args], timeout=35)


def shell(*args):
    return adb('shell', *args)


def nodes():
    for _ in range(4):
        try:
            shell('rm', '-f', '/sdcard/home-visual.xml')
            shell('uiautomator', 'dump', '/sdcard/home-visual.xml')
            xml = adb('exec-out', 'cat', '/sdcard/home-visual.xml')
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


def install(variant):
    shell('am', 'force-stop', PACKAGE)
    result = adb('install', '-r', '-g', f'verify-apks/{variant}.apk')
    assert b'Success' in result, result
    shell('cmd', 'appops', 'set', PACKAGE, 'SCHEDULE_EXACT_ALARM', 'allow')
    shell('am', 'start', '-W', '-n', f'{PACKAGE}/.MainActivity')
    shell('input', 'keyevent', '224')
    shell('wm', 'dismiss-keyguard')
    for attempt in range(3):
        time.sleep(4)
        capture(f'launch-{variant}')
        for label in ('ALLOW', 'Allow', '允许'):
            if tap(label):
                break
        if position('添加闹钟', False):
            return
        if attempt == 1:
            shell('am', 'force-stop', PACKAGE)
            shell('am', 'start', '-n', f'{PACKAGE}/.MainActivity')
    raise AssertionError(f'{variant}: alarm home is not accessible')


def stable_layout():
    # Android reports absolute bounds, so these values catch any layout shift
    # while allowing the system time and next-alarm countdown to advance.
    watched = ('添加闹钟', '07:00', '闹钟', '设置')
    seen = []
    for node in nodes():
        labels = (node.get('text', ''), node.get('content-desc', ''))
        if any(any(marker in text for marker in watched) for text in labels):
            seen.append((node.get('class'), node.get('bounds')))
    return seen


def capture(name):
    file = OUTPUT / f'{name}.png'
    file.write_bytes(adb('exec-out', 'screencap', '-p'))
    with Image.open(file) as image:
        assert image.size == SIZE, (name, image.size)
        return image.convert('RGB')


def compare(images):
    labels = ('Same backdrop / glass off', 'Same backdrop / native glass on')
    sheet = Image.new('RGB', (2 * 400, 884), '#f4f9fa')
    crop_sheet = Image.new('RGB', (2 * 400, 345), '#f4f9fa')
    sheet_text = ImageDraw.Draw(sheet)
    crop_text = ImageDraw.Draw(crop_sheet)
    for i, ((_, name), image, label) in enumerate(zip(VARIANTS, images, labels)):
        left = i * 400 + 5
        area = image.crop(CROP)
        area.save(OUTPUT / f'{name}-detail.png')
        sheet_text.text((left, 13), label, fill='#15505a')
        crop_text.text((left, 13), label, fill='#15505a')
        sheet.paste(image.resize((390, 844), Image.Resampling.LANCZOS), (left, 32))
        crop_sheet.paste(area.resize((390, 305), Image.Resampling.LANCZOS), (left, 32))
    sheet.save(OUTPUT / '04-home-side-by-side.png')
    crop_sheet.save(OUTPUT / '05-background-detail-side-by-side.png')
    for name, box in (
        ('06-left-edge', (0, 1260, 300, 1480)),
        ('07-right-edge', (485, 1120, 780, 1340)),
    ):
        width, height = box[2] - box[0], box[3] - box[1]
        row = Image.new('RGB', (2 * (width + 8), height + 31), '#f4f9fa')
        row_text = ImageDraw.Draw(row)
        for index, (image, label) in enumerate(zip(images, labels)):
            left = index * (width + 8) + 4
            row_text.text((left, 8), label, fill='#15505a')
            row.paste(image.crop(box), (left, 28))
        row.save(OUTPUT / f'{name}-side-by-side.png')

    difference = ImageChops.difference(images[0], images[1]).crop(CROP)
    changed = sum(max(pixel) > 20 for pixel in difference.getdata())
    print('Pixels visibly changed in the detail crop with native glass toggled:', changed)
    return changed


def main():
    OUTPUT.mkdir(exist_ok=True)
    shell('wm', 'size', '780x1688')
    shell('wm', 'density', '320')
    shell('settings', 'put', 'system', 'font_scale', '1.0')
    shell('input', 'keyevent', '224')
    shell('wm', 'dismiss-keyguard')
    adb('logcat', '-c')
    install('off')
    for repeat in ('每天 · 周一至周日', '工作日'):
        assert tap('添加闹钟', False), 'Add alarm'
        if tap('一次性 · 响铃一次', False) and not tap(repeat, False):
            shell('input', 'keyevent', '4')
        assert tap('保存'), 'Save alarm'
    time.sleep(6)
    fixture = stable_layout()
    assert fixture
    assert sum(
        '闹钟启用状态' in node.get('content-desc', '')
        for node in nodes()
    ) == 2, 'Expected exactly two visible saved alarms'
    images = [capture(VARIANTS[0][1])]
    for variant, name in VARIANTS[1:]:
        install(variant)
        assert stable_layout() == fixture, f'{variant}: accessible alarm layout changed'
        images.append(capture(name))
    changed = compare(images)
    assert tap('设置'), 'Settings tab is no longer tappable with glass on'
    assert position('精确闹钟权限', False), 'Settings did not render with glass on'
    capture('08-settings-glass-on-build')
    assert tap('闹钟'), 'Alarm tab could not be reopened'
    capture('09-home-glass-after-return')
    assert changed > 2200, 'The native A/B difference was below the pre-set threshold'
    logs = adb('logcat', '-d', '-v', 'brief', 'flutter:V', 'AndroidRuntime:E', '*:S').decode()
    assert 'Using the Impeller rendering backend' in logs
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
