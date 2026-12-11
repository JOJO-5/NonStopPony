import re
import subprocess
import time
import xml.etree.ElementTree as ET
from pathlib import Path

PACKAGE = "com.example.alarm_clock"
TITLE = "战马闹钟"
EVIDENCE = Path("icon-evidence")
UI_DUMP = "/sdcard/frozen-horse-launcher.xml"


def adb(*args):
    return subprocess.check_output(["adb", *args], timeout=30)


def shell(*args):
    return adb("shell", *args)


def screenshot(name):
    image = adb("exec-out", "screencap", "-p")
    assert image.startswith(b"\x89PNG"), name
    (EVIDENCE / f"{name}.png").write_bytes(image)


def find_visible_label(label, stage, package=None):
    for _ in range(8):
        try:
            shell("rm", "-f", UI_DUMP)
            shell("uiautomator", "dump", UI_DUMP)
            xml = adb("exec-out", "cat", UI_DUMP)
            (EVIDENCE / f"{stage}.xml").write_bytes(xml)
            for node in ET.fromstring(xml).iter("node"):
                if package and node.get("package") != package:
                    continue
                if label not in (node.get("text"), node.get("content-desc")):
                    continue
                bounds = [int(value) for value in re.findall(r"\d+", node.get("bounds", ""))]
                if len(bounds) == 4:
                    left, top, right, bottom = bounds
                    if left < right and top < bottom:
                        return (str((left + right) // 2), str((top + bottom) // 2))
        except (subprocess.CalledProcessError, subprocess.TimeoutExpired, ET.ParseError):
            pass
        time.sleep(0.8)
    raise AssertionError(f"{stage}: visible label not found: {label}")


EVIDENCE.mkdir(exist_ok=True)
assert shell("getprop", "ro.kernel.qemu").strip() == b"1", "Expected a test emulator"
try:
    assert b"Success" in adb("install", "-g", "icon-apk/app-debug.apk")
    print(f"Installed {PACKAGE}")
    shell("wm", "size", "780x1688")
    shell("wm", "density", "320")
    shell("input", "keyevent", "224")
    shell("wm", "dismiss-keyguard")
    shell("dumpsys", "deviceidle", "whitelist", f"+{PACKAGE}")
    shell("cmd", "appops", "set", PACKAGE, "SCHEDULE_EXACT_ALARM", "allow")
    shell("input", "keyevent", "KEYCODE_HOME")
    time.sleep(2)
    home = shell("cmd", "package", "resolve-activity", "--brief", "-a",
                 "android.intent.action.MAIN", "-c", "android.intent.category.HOME").decode()
    launcher = home.strip().splitlines()[-1].split("/", 1)[0]
    print("Launcher:", launcher)
    assert launcher and launcher != PACKAGE
    screenshot("01-launcher-home")
    shell("input", "swipe", "390", "1520", "390", "450", "400")
    time.sleep(2)
    screenshot("02-launcher-drawer")
    try:
        position = find_visible_label(TITLE, "launcher-drawer", launcher)
    except AssertionError:
        shell("input", "swipe", "390", "1380", "390", "600", "350")
        time.sleep(1)
        screenshot("03-launcher-drawer-scrolled")
        position = find_visible_label(TITLE, "launcher-drawer", launcher)
    screenshot("04-launcher-icon")
    shell("input", "tap", *position)
    find_visible_label("添加闹钟", "app-opened", PACKAGE)
    screenshot("05-app-opened-from-launcher")
    print("Found and tapped the installed icon in Android's launcher app drawer.")
finally:
    (EVIDENCE / "android.log").write_bytes(
        adb("logcat", "-d", "-v", "brief", "flutter:V", "AndroidRuntime:E", "*:S")
    )
