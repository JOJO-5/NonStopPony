"""Capture matching alarm and Settings screens with network and font caches off."""

import re
import subprocess
import time
import xml.etree.ElementTree as ET
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

OUTPUT = Path('preview')
PACKAGE = 'com.example.alarm_clock'
DIMS = (780, 1688)


def adb(*args):
    return subprocess.check_output(['adb', *args], timeout=35)


def shell(*args):
    return adb('shell', *args)


def nodes():
    for _ in range(4):
        try:
            shell('rm', '-f', '/sdcard/surface-comparison.xml')
            shell('uiautomator', 'dump', '/sdcard/surface-comparison.xml')
            xml = adb('exec-out', 'cat', '/sdcard/surface-comparison.xml')
            (OUTPUT / 'last-ui.xml').write_bytes(xml)
            return list(ET.fromstring(xml).iter('node'))
        except (subprocess.SubprocessError, ET.ParseError):
            time.sleep(0.5)
    raise RuntimeError('The Android accessibility tree was unavailable')


def position(label, exact=True):
    for node in nodes():
        candidates = [node.get('text', ''), *node.get('content-desc', '').splitlines()]
        if any(text.strip() == label if exact else label in text for text in candidates):
            left, top, right, bottom = map(int, re.findall(r'\d+', node.get('bounds', '')))
            if right > left and bottom > top:
                return str((left + right) // 2), str((top + bottom) // 2)
    return None


def tap(label, exact=True):
    point = position(label, exact)
    if point:
        shell('input', 'tap', *point)
        time.sleep(1.1)
        print('Tapped', label)
    return point is not None


def capture(name, dimensions=DIMS):
    file = OUTPUT / f'{name}.png'
    file.write_bytes(adb('exec-out', 'screencap', '-p'))
    with Image.open(file) as im:
        assert im.size == dimensions, (name, im.size)


def render_log(name):
    logs = adb('logcat', '-d', '-v', 'brief', 'flutter:V', 'AndroidRuntime:E', '*:S').decode()
    (OUTPUT / f'{name}.log').write_text(logs)
    return logs


def ensure_offline():
    assert shell('settings', 'get', 'global', 'airplane_mode_on').strip() == b'1'
    assert shell('settings', 'get', 'global', 'wifi_on').strip() == b'0'
    assert shell('settings', 'get', 'global', 'mobile_data').strip() == b'0'


def expect_no_font_cache():
    dirs = shell('run-as', PACKAGE, 'ls', '-1', '.').decode().splitlines()
    files = shell('run-as', PACKAGE, 'ls', '-1', 'files').decode().splitlines() if 'files' in dirs else []
    assert not any(name.lower().endswith('.ttf') for name in files), 'Unexpected cached font'


def launch(name, dimensions=DIMS):
    shell('am', 'start', '-W', '-n', f'{PACKAGE}/.MainActivity')
    for attempt in range(3):
        time.sleep(4)
        capture(f'launch-{name}', dimensions)
        if position('添加闹钟', False):
            return
        if tap('Allow') or tap('ALLOW') or tap('允许'):
            continue
        shell('input', 'keyevent', '224')
        shell('wm', 'dismiss-keyguard')
        if attempt == 1:
            shell('am', 'force-stop', PACKAGE)
            shell('am', 'start', '-n', f'{PACKAGE}/.MainActivity')
    raise AssertionError(f'{name}: the alarm home did not open')


def install(name):
    shell('am', 'force-stop', PACKAGE)
    assert b'Success' in adb('install', '-r', '-g', f'verify-apks/{name}.apk')
    shell('cmd', 'appops', 'set', PACKAGE, 'SCHEDULE_EXACT_ALARM', 'allow')
    ensure_offline()
    expect_no_font_cache()
    adb('logcat', '-c')
    launch(name)


def fixture_labels():
    return sorted([
        node.get('content-desc', '')
        for node in nodes()
        if '闹钟启用状态' in node.get('content-desc', '')
    ])


def set_up_alarms():
    for repeat in ('每天 · 周一至周日', '工作日'):
        assert tap('添加闹钟', False), 'Add alarm'
        if tap('一次性 · 响铃一次', False) and not tap(repeat, False):
            shell('input', 'keyevent', '4')
        assert tap('保存'), 'Save alarm'
    time.sleep(5)
    toggles = [
        node for node in nodes() if '闹钟启用状态' in node.get('content-desc', '')
    ]
    assert len(toggles) == 2, 'Expected two visible alarms'
    left, top, right, bottom = map(int, re.findall(r'\d+', toggles[1].get('bounds', '')))
    shell('input', 'tap', str((left + right) // 2), str((top + bottom) // 2))
    time.sleep(2)
    labels = fixture_labels()
    assert any('已开启' in name for name in labels), labels
    assert any('已停用' in name for name in labels), labels
    return labels


def settings():
    assert tap('设置'), 'Settings tab did not respond'
    assert position('精确闹钟权限', False), 'Exact-alarm permission row disappeared'
    assert position('默认铃声', False), 'Sound preferences disappeared'


def compare(page, region):
    names = [f'before-{page}', f'after-{page}']
    images = [Image.open(OUTPUT / f'{name}.png').convert('RGB') for name in names]
    sheet = Image.new('RGB', (810, 880), '#eff7f9')
    draw = ImageDraw.Draw(sheet)
    for index, (image, label) in enumerate(zip(images, ('Before', 'After'))):
        left = 8 + index * 405
        draw.text((left, 10), label, fill='#153849')
        sheet.paste(image.resize((390, 844), Image.Resampling.LANCZOS), (left, 29))
    sheet.save(OUTPUT / f'compare-{page}-390dp.png')
    difference = ImageChops.difference(*images).crop(region)
    changed = sum(max(pixel) >= 5 for pixel in difference.getdata())
    print(page, 'material pixels changed above threshold:', changed)
    assert changed >= 2500, f'{page}: no material difference was observed'


def font_evidence(pair):
    lines = []
    for label, logs in pair:
        variants = sorted(set(re.findall(r'unable to load font (NotoSansSC-[\w]+)', logs)))
        errors = len(re.findall(r'Unhandled Exception: Exception: Failed to load font', logs))
        lines.append(f'{label}: cache empty before launch; airplane mode enabled; '
                     f'failed font weights: {", ".join(variants) or "none"}; '
                     f'unhandled font errors: {errors}')
    (OUTPUT / 'offline-fonts.txt').write_text('\n'.join(lines) + '\n')
    print('\n'.join(lines))


def main():
    OUTPUT.mkdir(exist_ok=True)
    shell('wm', 'size', '780x1688')
    shell('wm', 'density', '320')
    shell('settings', 'put', 'system', 'font_scale', '1.0')
    shell('input', 'keyevent', '224')
    shell('wm', 'dismiss-keyguard')
    shell('svc', 'wifi', 'disable')
    shell('svc', 'data', 'disable')
    shell('cmd', 'connectivity', 'airplane-mode', 'enable')

    install('before')
    fixture = set_up_alarms()
    capture('before-home')
    settings()
    capture('before-settings')
    before_logs = render_log('offline-before')
    expect_no_font_cache()

    install('after')
    assert fixture_labels() == fixture, 'Alarm state differs after replacing the APK'
    capture('after-home')
    settings()
    capture('after-settings')
    after_logs = render_log('offline-after')
    font_evidence((('before', before_logs), ('after', after_logs)))
    assert 'Impeller rendering backend (OpenGLES)' in after_logs
    compare('home', (45, 638, 735, 1230))
    compare('settings', (45, 176, 730, 1390))

    for tab, heading, name in (
        ('日程', '工作与休息', 'schedule'),
        ('计时', '倒计时', 'timer'),
        ('秒表', '秒表计次', 'stopwatch'),
    ):
        assert tap(tab), tab
        assert position(heading), heading
        capture(f'after-{name}-390dp')

    shell('am', 'force-stop', PACKAGE)
    shell('wm', 'size', '720x1280')
    shell('settings', 'put', 'system', 'font_scale', '2.0')
    launch('large-font', (720, 1280))
    capture('after-home-360dp-200pct', (720, 1280))
    assert tap('设置')
    assert position('精确闹钟权限', False)
    capture('after-settings-360dp-200pct', (720, 1280))

    final_logs = render_log('renderer')
    assert not any(word in final_logs for word in (
        'A RenderFlex overflowed', 'EXCEPTION CAUGHT BY', 'FATAL EXCEPTION',
    )), final_logs[-6000:]


if __name__ == '__main__':
    try:
        main()
    finally:
        render_log('renderer')
