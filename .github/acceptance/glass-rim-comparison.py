import re
import subprocess
import time
import xml.etree.ElementTree as ET
from pathlib import Path

PACKAGE = "com.example.alarm_clock"
EVIDENCE = Path("glass-rim-evidence")


def adb(*args):
    return subprocess.check_output(["adb", *args], timeout=35)


def shell(*args):
    return adb("shell", *args)


def current_nodes():
    shell("uiautomator", "dump", "/sdcard/glass-rim.xml")
    xml = adb("exec-out", "cat", "/sdcard/glass-rim.xml")
    return xml, list(ET.fromstring(xml).iter("node"))


def wait_for_label(label):
    for _ in range(8):
        try:
            xml, nodes = current_nodes()
            for node in nodes:
                labels = [node.get("text", ""), *node.get("content-desc", "").splitlines()]
                if label in [value.strip() for value in labels]:
                    bounds = [int(value) for value in re.findall(r"\d+", node.get("bounds", ""))]
                    if len(bounds) == 4:
                        left, top, right, bottom = bounds
                        if left < right and top < bottom:
                            return xml, ((left + right) // 2, (top + bottom) // 2)
        except (subprocess.CalledProcessError, subprocess.TimeoutExpired, ET.ParseError):
            pass
        time.sleep(0.75)
    raise AssertionError(f"Visible label not found: {label}")


def capture(label, apk):
    assert b"Success" in adb("install", "-g", apk)
    shell("cmd", "appops", "set", PACKAGE, "SCHEDULE_EXACT_ALARM", "allow")
    adb("logcat", "-c")
    try:
        shell("am", "start", "-W", "-n", f"{PACKAGE}/.MainActivity")
        wait_for_label("战马闹钟")
        _, (x, y) = wait_for_label("计时")
        shell("input", "tap", str(x), str(y))
        xml, _ = wait_for_label("倒计时")
        (EVIDENCE / f"{label}-timer.xml").write_bytes(xml)
        png = adb("exec-out", "screencap", "-p")
        assert png.startswith(b"\x89PNG"), label
        (EVIDENCE / f"{label}-timer.png").write_bytes(png)
        print(f"{label}: installed, launched, and opened the same timer screen.")
    finally:
        log = adb("logcat", "-d", "-v", "brief", "flutter:V", "AndroidRuntime:E", "*:S")
        (EVIDENCE / f"{label}-renderer.log").write_bytes(log)
    assert b"Impeller rendering backend (OpenGLES)" in log, label


EVIDENCE.mkdir(exist_ok=True)
assert shell("getprop", "ro.kernel.qemu").strip() == b"1", "Expected a fresh simulator"
shell("wm", "size", "780x1688")
shell("wm", "density", "320")
shell("input", "keyevent", "224")
shell("wm", "dismiss-keyguard")
capture("baseline", "baseline-apk/app-debug.apk")
assert b"Success" in adb("uninstall", PACKAGE)
capture("experiment", "trial-apk/app-debug.apk")
